package main

import (
	"cmp"
	"errors"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"sync"
	"syscall"
	"time"

	"github.com/aethctl/ryomanager/i18n"

	"github.com/godbus/dbus/v5"
)

// Disk is one physical drive or attached image with everything on it, in order.
type Disk struct {
	ID        string   `json:"id"`
	Device    string   `json:"device"`
	Name      string   `json:"name"`
	Bus       string   `json:"bus"`
	Size      uint64   `json:"size"`
	Table     string   `json:"table"`
	System    bool     `json:"system"`
	Removable bool     `json:"removable"`
	CanEject  bool     `json:"canEject"`
	ReadOnly  bool     `json:"readOnly"`
	Health    string   `json:"health"`
	Regions   []Region `json:"regions"`
	Job       *DiskJob `json:"job"`
}

// Region is a volume or a stretch of unallocated space. ID is empty for space.
type Region struct {
	ID        string   `json:"id"`
	Device    string   `json:"device"`
	Kind      string   `json:"kind"`
	Offset    uint64   `json:"offset"`
	Size      uint64   `json:"size"`
	UUID      string   `json:"uuid"`
	Label     string   `json:"label"`
	Letter    string   `json:"letter"`
	FS        string   `json:"fs"`
	Used      uint64   `json:"used"`
	Available uint64   `json:"available"`
	Mounts    []string `json:"mounts"`
	// Ryoku or another volume is running from here.
	System bool   `json:"system"`
	Min    uint64 `json:"min"`
	Max    uint64 `json:"max"`
	// Why the size cannot change. Empty when it can.
	Fixed string `json:"fixed"`
	// Free space kept beyond the used bytes when shrinking is supported.
	ShrinkReserve uint64 `json:"shrinkReserve"`
	// The volume is unmounted for the length of a resize.
	Offline  bool `json:"offline"`
	CanCheck bool `json:"canCheck"`
}

type DiskJob struct {
	Operation string  `json:"operation"`
	Progress  float64 `json:"progress"`
	Known     bool    `json:"known"`
}

type DiskReport struct {
	Disks       []Disk   `json:"disks"`
	Filesystems []string `json:"filesystems"`
	Letters     []string `json:"letters"`
}

const (
	udName   = "org.freedesktop.UDisks2"
	udRoot   = dbus.ObjectPath("/org/freedesktop/UDisks2")
	udBlock  = udName + ".Block"
	udPart   = udName + ".Partition"
	udTable  = udName + ".PartitionTable"
	udFS     = udName + ".Filesystem"
	udDrive  = udName + ".Drive"
	udLoop   = udName + ".Loop"
	mebibyte = uint64(1 << 20)
)

// What UDisks reports a file system can do to its own size.
const (
	offlineShrink = 1 << (iota + 1)
	offlineGrow
	onlineShrink
	onlineGrow
)

var letterMount = regexp.MustCompile(`^/mnt/([D-Z])$`)

type udProps map[string]map[string]dbus.Variant
type udObjects map[dbus.ObjectPath]udProps

func prop[T any](p udProps, iface, name string) T {
	v, _ := p[iface][name].Value().(T)
	return v
}

func cString(b []byte) string { return strings.TrimRight(string(b), "\x00") }

type configItem struct {
	Type    string
	Details map[string]dbus.Variant
}

func systemBus() (*dbus.Conn, error) {
	conn, err := dbus.ConnectSystemBus()
	if err != nil {
		return nil, errors.New(i18n.T("the system bus is not available, so drives cannot be read"))
	}
	return conn, nil
}

func diskObjects(conn *dbus.Conn) (udObjects, error) {
	out := udObjects{}
	err := conn.Object(udName, udRoot).Call("org.freedesktop.DBus.ObjectManager.GetManagedObjects", 0).Store(&out)
	if err != nil {
		return nil, errors.New(i18n.T("UDisks is not running. Install udisks2 to manage drives"))
	}
	return out, nil
}

// Every item UDisks keeps for a volume in /etc/fstab.
func fstabItems(p udProps) []configItem {
	out := []configItem{}
	raw, _ := p[udBlock]["Configuration"].Value().([][]any)
	for _, entry := range raw {
		if len(entry) != 2 || entry[0] != "fstab" {
			continue
		}
		details, _ := entry[1].(map[string]dbus.Variant)
		out = append(out, configItem{"fstab", details})
	}
	return out
}

func itemDir(item configItem) string {
	b, _ := item.Details["dir"].Value().([]byte)
	return cString(b)
}

func mountPoints(p udProps) []string {
	raw := prop[[][]byte](p, udFS, "MountPoints")
	out := make([]string, 0, len(raw))
	for _, b := range raw {
		out = append(out, cString(b))
	}
	slices.Sort(out)
	return out
}

func systemMount(path string) bool {
	return slices.Contains([]string{"/", "/boot", "/boot/efi", "/efi", "/home", "/usr", "/var", "/nix"}, path)
}

type resizeRule struct {
	mode uint64
	tool string
}

// shrinkFloor leaves room to breathe: a file system needs some free space to
// work in, and the tools refuse a size they cannot reach.
func shrinkFloor(used uint64) uint64 {
	floor := used + max(used/10, 256*mebibyte)
	return (floor + mebibyte - 1) / mebibyte * mebibyte
}

// Where nothing is allocated. GPT keeps the last 33 sectors for its backup table.
func unallocated(size uint64, taken []Region, gpt bool) []Region {
	out := []Region{}
	end := size / mebibyte * mebibyte
	if gpt && size-end < 33*512 {
		end -= mebibyte
	}
	at := mebibyte
	add := func(until uint64) {
		until = until / mebibyte * mebibyte
		if until > at && until-at >= 8*mebibyte {
			out = append(out, Region{Kind: "free", Offset: at, Size: until - at})
		}
	}
	for _, r := range taken {
		add(r.Offset)
		at = max(at, (r.Offset+r.Size+mebibyte-1)/mebibyte*mebibyte)
	}
	add(end)
	return out
}

func region(p udProps, rules map[string]resizeRule, checks map[string]bool) Region {
	r := Region{
		Device: strings.TrimPrefix(cString(prop[[]byte](p, udBlock, "PreferredDevice")), "/dev/"),
		Kind:   "volume", Size: prop[uint64](p, udBlock, "Size"),
		Label: prop[string](p, udBlock, "IdLabel"), FS: prop[string](p, udBlock, "IdType"),
		Mounts: mountPoints(p), UUID: prop[string](p, udBlock, "IdUUID"),
	}
	_, isPart := p[udPart]
	if isPart {
		r.Offset = prop[uint64](p, udPart, "Offset")
		r.Size = prop[uint64](p, udPart, "Size")
		r.UUID = prop[string](p, udPart, "UUID")
		if r.Label == "" {
			r.Label = prop[string](p, udPart, "Name")
		}
		if prop[bool](p, udPart, "IsContainer") {
			r.Kind = "container"
		}
	}
	for _, item := range fstabItems(p) {
		dir := itemDir(item)
		if m := letterMount.FindStringSubmatch(dir); m != nil {
			r.Letter = m[1]
		}
		r.System = r.System || systemMount(dir)
	}
	for _, path := range r.Mounts {
		r.System = r.System || systemMount(path)
		var stat syscall.Statfs_t
		if r.Used == 0 && syscall.Statfs(path, &stat) == nil && stat.Bsize > 0 {
			r.Used = safeDelta(stat.Blocks, stat.Bfree) * uint64(stat.Bsize)
			r.Available = min(stat.Bavail, stat.Bfree) * uint64(stat.Bsize)
		}
	}
	switch usage := prop[string](p, udBlock, "IdUsage"); {
	case r.FS == "swap":
		r.Kind = "swap"
		r.System = prop[bool](p, udName+".Swapspace", "Active")
	case usage == "crypto":
		r.Kind = "locked"
	case usage == "raid":
		r.Kind = "member"
	case usage == "" && r.Kind == "volume":
		r.Kind = "raw"
	}
	// An open encrypted volume, LVM, RAID or a second Btrfs drive can carry the
	// running system without a mount of its own.
	holders, _ := os.ReadDir(filepath.Join("/sys/class/block", r.Device, "holders"))
	spans := r.FS == "btrfs" && btrfsDevices(prop[string](p, udBlock, "IdUUID")) > 1
	r.System = r.System || len(holders) > 0 || spans
	r.CanCheck = r.Kind == "volume" && checks[r.FS] && !r.System
	r.Min, r.Max = r.Size, r.Size
	rule, known := rules[r.FS]
	switch {
	case r.Kind == "locked":
		r.Fixed = i18n.T("Encrypted volumes keep their size here.")
	case r.Kind != "volume":
		r.Fixed = i18n.T("This area has no file system that can be resized.")
	case !isPart:
		r.Fixed = i18n.T("This volume fills the whole drive without a partition table.")
	case prop[bool](p, udBlock, "ReadOnly"):
		r.Fixed = i18n.T("This drive is read-only.")
	case !known || rule.mode == 0:
		r.Fixed = i18n.T("This file system cannot change size. Back up the files, then format the volume as another type.")
	case rule.tool != "":
		r.Fixed = i18n.Tf("Install %s to resize this volume.", rule.tool)
	case spans:
		r.Fixed = i18n.T("This Btrfs volume spans several drives.")
	case len(r.Mounts) == 0:
		r.Fixed = i18n.T("Mount the volume first, so the space it needs can be read.")
	case r.System && rule.mode&(onlineShrink|onlineGrow) == 0:
		r.Fixed = i18n.T("Resizing requires unmounting this volume. Ryoku is using it.")
	default:
		if rule.mode&(onlineShrink|offlineShrink) != 0 && !(r.System && rule.mode&onlineShrink == 0) {
			floor := shrinkFloor(r.Used)
			r.ShrinkReserve = floor - r.Used
			r.Min = min(r.Size, floor)
		}
		r.Offline = rule.mode&onlineShrink == 0
	}
	return r
}

func btrfsDevices(uuid string) int {
	list, _ := os.ReadDir(filepath.Join("/sys/fs/btrfs", uuid, "devices"))
	return len(list)
}

func diskList(objects udObjects, rules map[string]resizeRule, checks map[string]bool) []Disk {
	out := []Disk{}
	for path, p := range objects {
		if p[udBlock] == nil || p[udPart] != nil || prop[uint64](p, udBlock, "Size") == 0 || prop[bool](p, udBlock, "HintIgnore") {
			continue
		}
		drive := objects[prop[dbus.ObjectPath](p, udBlock, "Drive")]
		device := strings.TrimPrefix(cString(prop[[]byte](p, udBlock, "Device")), "/dev/")
		d := Disk{
			ID: string(path), Device: device, Size: prop[uint64](p, udBlock, "Size"),
			Table: prop[string](p, udTable, "Type"), ReadOnly: prop[bool](p, udBlock, "ReadOnly"), Regions: []Region{},
		}
		if drive == nil {
			// Device mapper and zram nodes have no drive. An attached image does belong here.
			file := cString(prop[[]byte](p, udLoop, "BackingFile"))
			if file == "" || d.ReadOnly {
				continue
			}
			d.Name, d.Bus, d.CanEject, d.Removable = filepath.Base(file), "image", true, true
		} else {
			if prop[bool](drive, udDrive, "Optical") {
				continue
			}
			d.Name = strings.TrimSpace(prop[string](drive, udDrive, "Vendor") + " " + prop[string](drive, udDrive, "Model"))
			d.Bus = cmp.Or(prop[string](drive, udDrive, "ConnectionBus"), busName(device))
			d.Removable = prop[bool](drive, udDrive, "Removable") || d.Bus == "usb"
			d.CanEject = d.Removable && (prop[bool](drive, udDrive, "CanPowerOff") || prop[bool](drive, udDrive, "Ejectable"))
			d.Health = driveHealth(drive)
		}
		if p[udTable] != nil {
			for _, id := range prop[[]dbus.ObjectPath](p, udTable, "Partitions") {
				if part := objects[id]; part != nil {
					r := region(part, rules, checks)
					r.ID = string(id)
					for _, inner := range objects {
						if prop[dbus.ObjectPath](inner, udBlock, "CryptoBackingDevice") == id {
							open := region(inner, rules, checks)
							r.Label, r.Mounts = cmp.Or(open.Label, r.Label), open.Mounts
							r.Used, r.Available = open.Used, open.Available
						}
					}
					d.Regions = append(d.Regions, r)
				}
			}
			slices.SortFunc(d.Regions, func(a, b Region) int { return cmp.Compare(a.Offset, b.Offset) })
			free := unallocated(d.Size, d.Regions, d.Table == "gpt")
			for i := range d.Regions {
				r := &d.Regions[i]
				mode := rules[r.FS].mode
				if r.Fixed != "" || mode&onlineGrow == 0 && (r.System || mode&offlineGrow == 0) {
					continue
				}
				end := r.Offset + r.Size
				for _, f := range free {
					if f.Offset >= end && f.Offset-end < mebibyte {
						r.Max = f.Offset + f.Size - r.Offset
					}
				}
			}
			d.Regions = append(d.Regions, free...)
			slices.SortFunc(d.Regions, func(a, b Region) int { return cmp.Compare(a.Offset, b.Offset) })
		} else if prop[string](p, udBlock, "IdUsage") != "" {
			r := region(p, rules, checks)
			r.ID = string(path)
			d.Regions = append(d.Regions, r)
		} else {
			d.Regions = append(d.Regions, Region{Kind: "free", Size: d.Size})
		}
		for _, r := range d.Regions {
			d.System = d.System || r.System
		}
		d.Job = diskJob(objects, d)
		out = append(out, d)
	}
	slices.SortFunc(out, func(a, b Disk) int {
		if a.System != b.System {
			if a.System {
				return -1
			}
			return 1
		}
		return cmp.Compare(a.Device, b.Device)
	})
	return out
}

func busName(device string) string {
	for _, name := range []string{"nvme", "mmcblk", "vd"} {
		if strings.HasPrefix(device, name) {
			return map[string]string{"nvme": "nvme", "mmcblk": "sd card", "vd": "virtual"}[name]
		}
	}
	return "internal"
}

func driveHealth(drive udProps) string {
	ata, nvme := udDrive+".Ata", udName+".NVMe.Controller"
	switch {
	case prop[bool](drive, ata, "SmartFailing"), len(prop[[]string](drive, nvme, "SmartCriticalWarning")) > 0:
		return "failing"
	case prop[uint64](drive, ata, "SmartUpdated") > 0, prop[uint64](drive, nvme, "SmartUpdated") > 0:
		return "good"
	}
	return ""
}

func diskJob(objects udObjects, d Disk) *DiskJob {
	ids := []string{d.ID}
	for _, r := range d.Regions {
		ids = append(ids, r.ID)
	}
	for _, p := range objects {
		job := udName + ".Job"
		for _, target := range prop[[]dbus.ObjectPath](p, job, "Objects") {
			if slices.Contains(ids, string(target)) {
				return &DiskJob{prop[string](p, job, "Operation"), prop[float64](p, job, "Progress"), prop[bool](p, job, "ProgressValid")}
			}
		}
	}
	return nil
}

type capabilities struct {
	once   sync.Once
	format []string
	resize map[string]resizeRule
	check  map[string]bool
}

// The file systems RyoManager offers. The package depends on each one's tools.
var diskFilesystems = []string{"ext4", "btrfs", "ntfs", "exfat", "vfat", "xfs", "f2fs", "ext3", "ext2"}

// What the installed tools can do does not change while the app is open.
func (c *capabilities) read(conn *dbus.Conn) {
	c.once.Do(func() {
		c.resize, c.check = map[string]resizeRule{}, map[string]bool{}
		manager := conn.Object(udName, udRoot+"/Manager")
		for _, fs := range diskFilesystems {
			var can struct {
				OK   bool
				Tool string
			}
			if manager.Call(udName+".Manager.CanFormat", 0, fs).Store(&can) == nil && can.OK && fs != "ext3" && fs != "ext2" {
				c.format = append(c.format, fs)
			}
			if manager.Call(udName+".Manager.CanCheck", 0, fs).Store(&can) == nil {
				c.check[fs] = can.OK
			}
			var size struct {
				OK   bool
				Mode uint64
				Tool string
			}
			if manager.Call(udName+".Manager.CanResize", 0, fs).Store(&size) == nil {
				tool := size.Tool
				if !size.OK && tool == "" {
					size.Mode = 0
				}
				c.resize[fs] = resizeRule{size.Mode, tool}
			}
		}
	})
}

func (a *App) Disks() (DiskReport, error) {
	conn, err := systemBus()
	if err != nil {
		return DiskReport{}, err
	}
	defer conn.Close()
	objects, err := diskObjects(conn)
	if err != nil {
		return DiskReport{}, err
	}
	a.disks.caps.read(conn)
	list := diskList(objects, a.disks.caps.resize, a.disks.caps.check)
	return DiskReport{Disks: list, Filesystems: a.disks.caps.format, Letters: freeLetters(list)}, nil
}

func freeLetters(list []Disk) []string {
	taken := map[string]bool{}
	for _, d := range list {
		for _, r := range d.Regions {
			taken[r.Letter] = true
		}
	}
	// A letter can belong to a drive that is not connected right now.
	fstab, _ := os.ReadFile("/etc/fstab")
	for line := range strings.Lines(string(fstab)) {
		if f := strings.Fields(line); len(f) > 1 {
			if m := letterMount.FindStringSubmatch(f[1]); m != nil {
				taken[m[1]] = true
			}
		}
	}
	out := []string{}
	for letter := 'D'; letter <= 'Z'; letter++ {
		if !taken[string(letter)] {
			out = append(out, string(letter))
		}
	}
	return out
}

type diskState struct {
	caps capabilities
	busy sync.Mutex
}

// watchDisks tells the page when a drive is plugged in, removed or changed.
func (a *App) watchDisks() {
	conn, err := systemBus()
	if err != nil {
		return
	}
	defer conn.Close()
	for _, name := range []string{"InterfacesAdded", "InterfacesRemoved", "PropertiesChanged"} {
		if conn.AddMatchSignal(dbus.WithMatchSender(udName), dbus.WithMatchMember(name)) != nil {
			return
		}
	}
	signals := make(chan *dbus.Signal, 32)
	conn.Signal(signals)
	var pending <-chan time.Time
	for {
		select {
		case _, ok := <-signals:
			if !ok {
				return
			}
			if pending == nil {
				pending = time.After(250 * time.Millisecond)
			}
		case <-pending:
			pending = nil
			emitEvent("disks", nil)
		case <-a.ctx.Done():
			return
		}
	}
}
