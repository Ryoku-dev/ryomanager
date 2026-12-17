package main

import (
	"bytes"
	"crypto/sha256"
	"math/rand"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/godbus/dbus/v5"
)

func TestSystemResizeLimits(t *testing.T) {
	v := dbus.MakeVariant
	objects := udObjects{
		"/image": {
			udBlock: {"Size": v(4096 * mebibyte)},
			udLoop:  {"BackingFile": v([]byte("image"))},
			udTable: {"Type": v("gpt"), "Partitions": v([]dbus.ObjectPath{"/volume"})},
		},
		"/volume": {
			udBlock: {"IdType": v("testfs"), "IdUsage": v("filesystem"), "PreferredDevice": v([]byte("/dev/testvolume"))},
			udPart:  {"Offset": v(mebibyte), "Size": v(2048 * mebibyte)},
			udFS:    {"MountPoints": v([][]byte{[]byte("/")})},
		},
	}
	check := func(mode uint64) Region {
		return diskList(objects, map[string]resizeRule{"testfs": {mode: mode}}, nil)[0].Regions[0]
	}
	if r := check(offlineGrow | offlineShrink); r.Fixed == "" || r.Min != r.Size || r.Max != r.Size {
		t.Fatalf("offered to unmount the system volume: %+v", r)
	}
	if r := check(onlineShrink | offlineGrow); r.Fixed != "" || r.Max != r.Size || r.ShrinkReserve != shrinkFloor(r.Used)-r.Used {
		t.Fatalf("unexpected online shrink limits: %+v", r)
	}
	if r := check(onlineGrow | offlineShrink); r.Fixed != "" || r.Min != r.Size || r.Max <= r.Size || r.ShrinkReserve != 0 {
		t.Fatalf("unexpected online growth limits: %+v", r)
	}
}

func TestUnallocated(t *testing.T) {
	const gib = 1024 * mebibyte
	for _, c := range []struct {
		name  string
		size  uint64
		taken []Region
		gpt   bool
		want  [][2]uint64
	}{
		{"empty gpt", 8 * gib, nil, true, [][2]uint64{{mebibyte, 8*gib - 2*mebibyte}}},
		{"empty dos", 8 * gib, nil, false, [][2]uint64{{mebibyte, 8*gib - mebibyte}}},
		{"hole between", 8 * gib, []Region{{Offset: mebibyte, Size: gib}, {Offset: 4 * gib, Size: 4*gib - 2*mebibyte}}, true,
			[][2]uint64{{gib + mebibyte, 3*gib - mebibyte}}},
		{"crumbs are not space", 2 * gib, []Region{{Offset: mebibyte + 512, Size: 2*gib - 3*mebibyte}}, true, nil},
		{"container counts once", 8 * gib, []Region{{Offset: mebibyte, Size: 4 * gib}, {Offset: 2 * mebibyte, Size: gib}}, false,
			[][2]uint64{{4*gib + mebibyte, 4*gib - mebibyte}}},
	} {
		got := unallocated(c.size, c.taken, c.gpt)
		if len(got) != len(c.want) {
			t.Fatalf("%s: got %v, want %v", c.name, got, c.want)
		}
		for i, r := range got {
			if r.Offset != c.want[i][0] || r.Size != c.want[i][1] || r.Kind != "free" {
				t.Errorf("%s: got %v, want %v", c.name, got, c.want)
			}
		}
	}
}

func TestDiskNames(t *testing.T) {
	for _, c := range []struct {
		name, fs string
		ok       bool
	}{{"Games", "ext4", true}, {"a/b", "ext4", false}, {"new\nline", "btrfs", false}, {"much too long name", "vfat", false}, {"", "ntfs", true}} {
		if err := checkDiskName(c.name, c.fs); (err == nil) != c.ok {
			t.Errorf("%q on %s: %v", c.name, c.fs, err)
		}
	}
}

// Runs the real changes on image files. scripts/disk-test.sh provides a private
// UDisks, bus and /etc, and is the only thing that sets the variable.
func TestDiskChanges(t *testing.T) {
	images := os.Getenv("RYOMANAGER_DISK_IMAGES")
	if images == "" {
		t.Skip("run scripts/disk-test.sh")
	}
	const gib = 1024 * mebibyte
	image := filepath.Join(images, "drive.img")
	f, err := os.Create(image)
	if err != nil {
		t.Fatal(err)
	}
	if err := f.Truncate(int64(4 * gib)); err != nil {
		t.Fatal(err)
	}
	f.Close()
	out, err := exec.Command("losetup", "--find", "--show", "--partscan", image).CombinedOutput()
	if err != nil {
		t.Fatal(string(out))
	}
	loop := strings.TrimSpace(string(out))
	t.Cleanup(func() { exec.Command("losetup", "-d", loop).Run() })

	app := &App{}
	read := func() Disk {
		t.Helper()
		for range 50 {
			report, err := app.Disks()
			if err != nil {
				t.Fatal(err)
			}
			for _, d := range report.Disks {
				if "/dev/"+d.Device == loop {
					return d
				}
			}
			time.Sleep(100 * time.Millisecond)
		}
		t.Fatal("the image never appeared")
		return Disk{}
	}
	change := func(c DiskChange, r Region) error {
		d := read()
		c.Disk, c.ID, c.UUID, c.Offset, c.Size = d.ID, r.ID, r.UUID, r.Offset, r.Size
		return app.ChangeDisk(c)
	}
	must := func(c DiskChange, r Region) {
		t.Helper()
		start := time.Now()
		if err := change(c, r); err != nil {
			t.Fatalf("%s: %v", c.Action, err)
		}
		t.Logf("%-8s %s", c.Action, time.Since(start).Round(time.Millisecond))
		time.Sleep(300 * time.Millisecond)
	}
	find := func(kind string) Region {
		t.Helper()
		for _, r := range read().Regions {
			if r.Kind == kind {
				return r
			}
		}
		t.Fatalf("no %s region in %+v", kind, read().Regions)
		return Region{}
	}

	must(DiskChange{Action: "setup"}, Region{})
	if d := read(); d.Table != "gpt" || len(d.Regions) != 1 || d.Regions[0].Kind != "free" {
		t.Fatalf("setup left %+v", d)
	}
	payload := make([]byte, 40*mebibyte)
	rand.New(rand.NewSource(1)).Read(payload)
	sum := sha256.Sum256(payload)

	for _, fs := range []string{"ext4", "btrfs", "ntfs", "exfat", "vfat"} {
		t.Run(fs, func(t *testing.T) {
			must(DiskChange{Action: "create", FS: fs, Name: "Games", Letter: "E", Target: 2 * gib}, find("free"))
			v := find("volume")
			if v.FS != fs || v.Letter != "E" || len(v.Mounts) != 1 || v.Mounts[0] != "/mnt/E" || v.Size != 2*gib {
				t.Fatalf("created %+v", v)
			}
			if !strings.EqualFold(v.Label, "Games") {
				t.Errorf("label is %q", v.Label)
			}
			fstab, _ := os.ReadFile("/etc/fstab")
			if !bytes.Contains(fstab, []byte("x-gvfs-name="+url.PathEscape(driveName(v.Label, "E")))) {
				t.Errorf("fstab has no drive name:\n%s", fstab)
			}
			file := "/mnt/E/data"
			if err := os.WriteFile(file, payload, 0o600); err != nil {
				t.Fatal(err)
			}
			intact := func(step string) {
				t.Helper()
				b, err := os.ReadFile("/mnt/" + find("volume").Letter + "/data")
				if err != nil || sha256.Sum256(b) != sum {
					t.Fatalf("%s damaged the file: %v", step, err)
				}
			}
			v = find("volume")
			if v.Fixed != "" {
				t.Log(v.Fixed)
				if err := change(DiskChange{Action: "resize", Target: gib}, v); err == nil {
					t.Error("resized a volume that cannot change size")
				}
			} else {
				t.Logf("min %d MiB, max %d MiB, used %d MiB", v.Min/mebibyte, v.Max/mebibyte, v.Used/mebibyte)
				if err := change(DiskChange{Action: "resize", Target: v.Min - mebibyte}, v); err == nil {
					t.Error("shrank below what the files need")
				}
				must(DiskChange{Action: "resize", Target: gib}, v)
				if got := find("volume"); got.Size != gib || got.Letter != "E" {
					t.Fatalf("shrank to %+v", got)
				}
				intact("shrink")
				if err := change(DiskChange{Action: "delete"}, v); err == nil {
					t.Fatal("accepted a change made for an old layout")
				}
				v = find("volume")
				must(DiskChange{Action: "resize", Target: v.Max}, v)
				if got := find("volume"); got.Size != v.Max || got.Available < gib {
					t.Fatalf("grew to %+v", got)
				}
				intact("grow")
			}
			must(DiskChange{Action: "rename", Name: "MUSIC"}, find("volume"))
			if got := find("volume"); got.Label != "MUSIC" || len(got.Mounts) != 1 {
				t.Fatalf("renamed to %+v", got)
			}
			must(DiskChange{Action: "letter", Letter: "M"}, find("volume"))
			intact("a new letter")
			if find("volume").CanCheck {
				must(DiskChange{Action: "check"}, find("volume"))
			}
			must(DiskChange{Action: "letter"}, find("volume"))
			if got := find("volume"); got.Letter != "" {
				t.Fatalf("kept its letter: %+v", got)
			}
			fstab, _ = os.ReadFile("/etc/fstab")
			if bytes.Contains(fstab, []byte("/mnt/")) {
				t.Errorf("fstab kept the letter:\n%s", fstab)
			}
			must(DiskChange{Action: "format", FS: "ext4", Name: "Second", Letter: "F"}, find("volume"))
			if got := find("volume"); got.Label != "Second" || got.Mounts[0] != "/mnt/F" {
				t.Fatalf("formatted to %+v", got)
			}
			must(DiskChange{Action: "delete"}, find("volume"))
			fstab, _ = os.ReadFile("/etc/fstab")
			if d := read(); len(d.Regions) != 1 || d.Regions[0].Kind != "free" || bytes.Contains(fstab, []byte("/mnt/")) {
				t.Fatalf("delete left %+v\n%s", d.Regions, fstab)
			}
		})
	}
	must(DiskChange{Action: "eject"}, Region{})
}

// An optional dependency never installs: resize asked people for ntfsresize.
func TestPackageDependsOnDiskTools(t *testing.T) {
	pkgbuild, err := os.ReadFile("packaging/arch/PKGBUILD")
	if err != nil {
		t.Fatal(err)
	}
	text := string(pkgbuild)
	start := strings.Index(text, "\ndepends=(")
	depends := text[start : start+strings.Index(text[start:], ")")]
	tools := map[string]string{"ext4": "e2fsprogs", "ext3": "e2fsprogs", "ext2": "e2fsprogs", "btrfs": "btrfs-progs", "ntfs": "ntfsprogs", "exfat": "exfatprogs", "vfat": "dosfstools", "xfs": "xfsprogs", "f2fs": "f2fs-tools"}
	for _, fs := range diskFilesystems {
		pkg, ok := tools[fs]
		if !ok {
			t.Fatalf("no package named for %s", fs)
		}
		if !strings.Contains(depends, "'"+pkg+"'") {
			t.Errorf("%s needs %s in depends", fs, pkg)
		}
	}
	for _, pkg := range []string{"udisks2", "ntfs-3g", "parted", "iproute2", "nftables"} {
		if !strings.Contains(depends, "'"+pkg+"'") {
			t.Errorf("%s missing from depends", pkg)
		}
	}
}
