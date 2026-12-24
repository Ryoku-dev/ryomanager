package main

import (
	"cmp"
	"errors"
	"fmt"
	"net/url"
	"os"
	"os/user"
	"slices"
	"strings"
	"time"
	"unicode"

	"github.com/aethctl/ryomanager/i18n"

	"github.com/godbus/dbus/v5"
)

// DiskChange names one change and the exact place it was chosen for. Every
// value is checked against the drive again before anything is written.
type DiskChange struct {
	Action string `json:"action"`
	Disk   string `json:"disk"`
	ID     string `json:"id"`
	UUID   string `json:"uuid"`
	Offset uint64 `json:"offset"`
	Size   uint64 `json:"size"`
	Target uint64 `json:"target"`
	Name   string `json:"name"`
	Letter string `json:"letter"`
	FS     string `json:"fs"`
}

var diskNameLimit = map[string]int{"ext4": 16, "vfat": 11, "exfat": 11, "ntfs": 32, "btrfs": 255, "xfs": 12, "f2fs": 255}

func checkDiskName(name, fs string) error {
	if strings.ContainsFunc(name, unicode.IsControl) || strings.ContainsAny(name, `/\`) {
		return errors.New(i18n.T("a drive name cannot contain slashes or control characters"))
	}
	if limit := cmp.Or(diskNameLimit[fs], 16); len(name) > limit {
		return fmt.Errorf(i18n.T("a %s name can be at most %d characters"), strings.ToUpper(fs), limit)
	}
	return nil
}

// UDisks prefixes its replies with the D-Bus error name and the tool's full output.
func diskError(err error) error {
	if err == nil {
		return nil
	}
	var bus dbus.Error
	if !errors.As(err, &bus) {
		return err
	}
	switch name := strings.TrimPrefix(bus.Name, udName+".Error."); {
	case strings.HasPrefix(name, "NotAuthorizedDismissed"):
		return errors.New(i18n.T("the password prompt was closed, so nothing changed"))
	case strings.HasPrefix(name, "NotAuthorized"):
		return errors.New(i18n.T("this change needs an administrator, so nothing changed"))
	case name == "DeviceBusy":
		return errors.New(i18n.T("an app is still using this volume. Close it, or find it under Open files, then try again"))
	}
	text := strings.TrimSpace(bus.Error())
	if strings.Contains(text, "Text file busy") {
		return errors.New(i18n.T("the swap file is in the part being freed. Choose a larger size, or turn swap off first"))
	}
	if len(text) > 400 {
		text = text[:400] + "…"
	}
	return errors.New(text)
}

type diskWork struct {
	conn    *dbus.Conn
	caps    *capabilities
	objects udObjects
	disk    Disk
	region  Region
	change  DiskChange
}

func (w *diskWork) call(id, method string, args ...any) *dbus.Call {
	return w.conn.Object(udName, dbus.ObjectPath(id)).Call(udName+"."+method, 0, args...)
}

func withOptions(pairs ...any) map[string]dbus.Variant {
	out := map[string]dbus.Variant{}
	for i := 0; i+1 < len(pairs); i += 2 {
		out[pairs[i].(string)] = dbus.MakeVariant(pairs[i+1])
	}
	return out
}

// load reads the drive again and finds the region the change was made for.
func (w *diskWork) load() error {
	var err error
	if w.objects, err = diskObjects(w.conn); err != nil {
		return err
	}
	list := diskList(w.objects, w.caps.resize, w.caps.check)
	i := slices.IndexFunc(list, func(d Disk) bool { return d.ID == w.change.Disk })
	if i < 0 {
		return errors.New(i18n.T("that drive is no longer connected"))
	}
	w.disk = list[i]
	if w.change.Action == "eject" || w.change.Action == "setup" {
		return nil
	}
	for _, r := range w.disk.Regions {
		if r.ID == w.change.ID && r.UUID == w.change.UUID && r.Offset == w.change.Offset && r.Size == w.change.Size {
			w.region = r
			return nil
		}
	}
	return errors.New(i18n.T("the drive changed since you opened it. Check the new layout, then try again"))
}

func (a *App) ChangeDisk(change DiskChange) error {
	if !a.disks.busy.TryLock() {
		return errors.New(i18n.T("another drive change is still running"))
	}
	defer a.disks.busy.Unlock()
	conn, err := systemBus()
	if err != nil {
		return err
	}
	defer conn.Close()
	a.disks.caps.read(conn)
	w := &diskWork{conn: conn, caps: &a.disks.caps, change: change}
	if err := w.load(); err != nil {
		return err
	}
	if w.disk.ReadOnly && !slices.Contains([]string{"mount", "unmount", "eject"}, change.Action) {
		return errors.New(i18n.T("this drive is read-only"))
	}
	return diskError(w.run())
}

func (w *diskWork) run() error {
	c, r := w.change, w.region
	if r.System && slices.Contains([]string{"unmount", "letter", "rename", "format", "delete", "check", "repair"}, c.Action) {
		return errors.New(i18n.T("Ryoku or another volume is running from here, so it stays as it is"))
	}
	if c.Action != "create" && c.Action != "eject" && c.Action != "setup" && r.ID == "" {
		return errors.New(i18n.T("choose a volume first"))
	}
	switch c.Action {
	case "mount":
		return w.mount()
	case "unmount":
		return w.unmount()
	case "eject":
		return w.eject()
	case "check", "repair":
		return w.check()
	case "rename":
		return w.rename()
	case "letter":
		return w.setLetter(c.Letter)
	case "resize":
		return w.resize()
	case "create":
		return w.create()
	case "format":
		return w.format()
	case "delete":
		return w.remove()
	case "setup":
		return w.setup()
	}
	return errors.New("unknown drive change")
}

func (w *diskWork) mount() error { return w.call(w.region.ID, "Filesystem.Mount", withOptions()).Err }

// A volume can be mounted in several places. UDisks releases one at a time.
func (w *diskWork) unmount() error {
	for range w.region.Mounts {
		if err := w.call(w.region.ID, "Filesystem.Unmount", withOptions()).Err; err != nil {
			return err
		}
	}
	w.region.Mounts = nil
	return nil
}

// offline runs work with the volume unmounted, then mounts it again.
func (w *diskWork) offline(work func() error) error {
	mounts := w.region.Mounts
	if err := w.unmount(); err != nil {
		return err
	}
	err := work()
	if len(mounts) > 0 {
		w.region.Mounts = mounts
		err = errors.Join(err, w.mount())
	}
	return err
}

func (w *diskWork) eject() error {
	if w.disk.System {
		return errors.New(i18n.T("Ryoku is running from this drive"))
	}
	for _, r := range w.disk.Regions {
		w.region = r
		if err := w.unmount(); err != nil {
			return err
		}
	}
	if w.disk.Bus == "image" {
		return w.call(w.disk.ID, "Loop.Delete", withOptions()).Err
	}
	drive := string(prop[dbus.ObjectPath](w.objects[dbus.ObjectPath(w.disk.ID)], udBlock, "Drive"))
	if prop[bool](w.objects[dbus.ObjectPath(drive)], udDrive, "CanPowerOff") {
		return w.call(drive, "Drive.PowerOff", withOptions()).Err
	}
	return w.call(drive, "Drive.Eject", withOptions()).Err
}

func (w *diskWork) check() error {
	return w.offline(func() error {
		verb, failed := "Filesystem.Check", i18n.T("errors were found. Back up the files, then run Repair")
		if w.change.Action == "repair" {
			verb, failed = "Filesystem.Repair", i18n.T("some errors could not be repaired. Back up the files, then format the volume")
		}
		var clean bool
		if err := w.call(w.region.ID, verb, withOptions()).Store(&clean); err != nil {
			return err
		}
		if !clean {
			return errors.New(failed)
		}
		return nil
	})
}

func (w *diskWork) rename() error {
	if w.region.Kind != "volume" {
		return errors.New(i18n.T("only a volume with a file system has a name"))
	}
	name := strings.TrimSpace(w.change.Name)
	if err := checkDiskName(name, w.region.FS); err != nil {
		return err
	}
	set := func() error { return w.call(w.region.ID, "Filesystem.SetLabel", name, withOptions()).Err }
	var err error
	if slices.Contains([]string{"ext4", "btrfs"}, w.region.FS) {
		err = set()
	} else {
		err = w.offline(set)
	}
	if err == nil && w.region.Letter != "" {
		// The name shown in Files carries the letter too.
		w.region.Label = name
		err = w.setLetter(w.region.Letter)
	}
	return err
}

func fstabItem(p udProps, r Region, letter string) configItem {
	opts := []string{"users", "exec", "nofail", "x-systemd.device-timeout=5s", "x-gvfs-show",
		"x-gvfs-name=" + url.PathEscape(driveName(r.Label, letter))}
	if slices.Contains([]string{"vfat", "exfat", "ntfs"}, r.FS) {
		if u, err := caller(); err == nil {
			opts = append(opts, "uid="+u.Uid, "gid="+u.Gid, "umask=022")
		}
	}
	text := func(s string) dbus.Variant { return dbus.MakeVariant(append([]byte(s), 0)) }
	return configItem{"fstab", map[string]dbus.Variant{
		"fsname": text("UUID=" + prop[string](p, udBlock, "IdUUID")),
		"dir":    text("/mnt/" + letter),
		"type":   text("auto"),
		"opts":   text(strings.Join(opts, ",")),
		"freq":   dbus.MakeVariant(int32(0)),
		"passno": dbus.MakeVariant(int32(0)),
	}}
}

func driveName(label, letter string) string {
	return cmp.Or(label, "Drive") + " (" + letter + ":)"
}

func caller() (*user.User, error) {
	if id := os.Getenv("PKEXEC_UID"); id != "" {
		return user.LookupId(id)
	}
	return user.Current()
}

// setLetter keeps the volume at /mnt/<letter> across restarts, or lets it go
// with an empty letter. Only entries this app made are ever replaced.
func (w *diskWork) setLetter(letter string) error {
	if w.region.Kind != "volume" {
		return errors.New(i18n.T("only a volume with a file system can have a letter"))
	}
	if letter != "" && letter != w.region.Letter && !slices.Contains(freeLetters(nil), letter) {
		return errors.New(i18n.T("choose an unused letter from D to Z"))
	}
	p := w.objects[dbus.ObjectPath(w.region.ID)]
	if prop[string](p, udBlock, "IdUUID") == "" {
		return errors.New(i18n.T("this volume has no identifier, so a letter would not follow it"))
	}
	var old *configItem
	for _, item := range fstabItems(p) {
		if letterMount.MatchString(itemDir(item)) {
			old = &item
		} else {
			return errors.New(i18n.T("this volume already has its own entry in /etc/fstab. Edit it there"))
		}
	}
	mounted := len(w.region.Mounts) > 0
	if err := w.unmount(); err != nil {
		return err
	}
	var err error
	switch {
	case old == nil && letter == "":
	case letter == "":
		err = w.call(w.region.ID, "Block.RemoveConfigurationItem", *old, withOptions()).Err
	case old == nil:
		err = w.call(w.region.ID, "Block.AddConfigurationItem", fstabItem(p, w.region, letter), withOptions()).Err
	default:
		err = w.call(w.region.ID, "Block.UpdateConfigurationItem", *old, fstabItem(p, w.region, letter), withOptions()).Err
	}
	if mounted || letter != "" {
		err = errors.Join(err, w.mount())
	}
	return err
}

// resize never lets the partition become smaller than what is in it: the file
// system shrinks first with room to spare, then the partition, and the file
// system fills whatever is left.
func (w *diskWork) resize() error {
	r, target := w.region, w.change.Target/mebibyte*mebibyte
	if r.Fixed != "" {
		return errors.New(r.Fixed)
	}
	if target == r.Size {
		return nil
	}
	if target < r.Min || target > r.Max {
		return fmt.Errorf(i18n.T("choose a size between %d and %d MiB"), r.Min/mebibyte, r.Max/mebibyte)
	}
	shrink := target < r.Size
	mode := w.caps.resize[r.FS].mode
	need := uint64(onlineGrow)
	if shrink {
		need = onlineShrink
	}
	fs := func(size uint64) error {
		err := w.call(r.ID, "Filesystem.Resize", size, withOptions()).Err
		if err == nil && r.FS == "ntfs" {
			// ntfsresize asks for a Windows check every time, and nothing can
			// mount or resize the volume again until that mark is cleared.
			err = w.call(r.ID, "Filesystem.Repair", withOptions()).Err
		}
		return err
	}
	part := func() error { return w.call(r.ID, "Partition.Resize", target, withOptions()).Err }
	work := func() error {
		if shrink {
			if err := fs(target - 8*mebibyte); err != nil {
				return err
			}
			if err := part(); err != nil {
				return errors.Join(err, fs(0))
			}
			return fs(0)
		}
		if err := part(); err != nil {
			return err
		}
		return fs(0)
	}
	if mode&need == 0 {
		if r.System {
			return errors.New(i18n.T("this volume has to be unmounted to change size, and Ryoku is running from it"))
		}
		return w.offline(work)
	}
	return work()
}

func partitionType(table, fs string) string {
	windows := slices.Contains([]string{"ntfs", "exfat", "vfat"}, fs)
	if table == "dos" {
		switch {
		case fs == "vfat":
			return "0x0c"
		case windows:
			return "0x07"
		}
		return "0x83"
	}
	if windows {
		return "ebd0a0a2-b9e5-4433-87c0-68b6b72699c7"
	}
	return "0fc63daf-8483-4772-8e79-3d69d8477de4"
}

func (w *diskWork) newVolume() (string, error) {
	fs := w.change.FS
	if !slices.Contains(w.caps.format, fs) {
		return "", errors.New(i18n.T("the tools for that file system are not installed"))
	}
	name := strings.TrimSpace(w.change.Name)
	if w.change.Letter != "" && w.change.Letter != w.region.Letter && !slices.Contains(freeLetters(nil), w.change.Letter) {
		return "", errors.New(i18n.T("choose an unused letter from D to Z"))
	}
	return name, checkDiskName(name, fs)
}

// UDisks answers before udev has read the new volume's identifier.
func (w *diskWork) settle(id string) error {
	for range 40 {
		objects, err := diskObjects(w.conn)
		if err != nil {
			return err
		}
		if p := objects[dbus.ObjectPath(id)]; p != nil && prop[string](p, udBlock, "IdUUID") != "" {
			w.objects = objects
			w.region = region(p, w.caps.resize, w.caps.check)
			w.region.ID = id
			return nil
		}
		time.Sleep(100 * time.Millisecond)
	}
	return errors.New(i18n.T("the new volume has not appeared. Refresh the page"))
}

func (w *diskWork) finish(id string) error {
	if err := w.settle(id); err != nil {
		return err
	}
	if w.change.Letter != "" {
		return w.setLetter(w.change.Letter)
	}
	if len(w.region.Mounts) > 0 {
		return nil
	}
	return w.mount()
}

func (w *diskWork) create() error {
	name, err := w.newVolume()
	if err != nil {
		return err
	}
	if w.region.Kind != "free" {
		return errors.New(i18n.T("choose unallocated space first"))
	}
	size := w.change.Target / mebibyte * mebibyte
	if size < 64*mebibyte || size > w.region.Size {
		return errors.New(i18n.T("choose a size that fits the unallocated space, 64 MiB or more"))
	}
	if w.disk.Table == "" {
		if err := w.call(w.disk.ID, "Block.Format", "gpt", withOptions()).Err; err != nil {
			return err
		}
		w.disk.Table, w.region.Offset = "gpt", mebibyte
		size = min(size, w.region.Size/mebibyte*mebibyte-3*mebibyte)
	}
	var made dbus.ObjectPath
	err = w.call(w.disk.ID, "PartitionTable.CreatePartitionAndFormat", w.region.Offset, size,
		partitionType(w.disk.Table, w.change.FS), "", withOptions(), w.change.FS,
		withOptions("label", name, "take-ownership", true)).Store(&made)
	if err != nil {
		return err
	}
	return w.finish(string(made))
}

func (w *diskWork) format() error {
	name, err := w.newVolume()
	if err != nil {
		return err
	}
	if w.region.Kind == "container" || w.region.Kind == "member" {
		return errors.New(i18n.T("this area holds other volumes, so it cannot be formatted here"))
	}
	if err := w.unmount(); err != nil {
		return err
	}
	err = w.call(w.region.ID, "Block.Format", w.change.FS, withOptions("label", name, "take-ownership", true,
		"tear-down", true, "update-partition-type", true)).Err
	if err != nil {
		return err
	}
	return w.finish(w.region.ID)
}

func (w *diskWork) remove() error {
	if w.objects[dbus.ObjectPath(w.region.ID)][udPart] == nil {
		return errors.New(i18n.T("this volume fills the whole drive. Set up the drive again instead"))
	}
	if w.region.Kind == "container" || w.region.Kind == "member" {
		return errors.New(i18n.T("this area holds other volumes, so it cannot be deleted here"))
	}
	if err := w.unmount(); err != nil {
		return err
	}
	return w.call(w.region.ID, "Partition.Delete", withOptions("tear-down", true)).Err
}

// setup erases a whole drive and leaves one unallocated stretch on it.
func (w *diskWork) setup() error {
	if w.disk.System {
		return errors.New(i18n.T("Ryoku is running from this drive"))
	}
	for _, r := range w.disk.Regions {
		w.region = r
		if err := w.unmount(); err != nil {
			return err
		}
	}
	return w.call(w.disk.ID, "Block.Format", "gpt", withOptions("tear-down", true)).Err
}
