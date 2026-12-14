package main

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"syscall"
	"testing"
)

func TestSharedVolumesAndPrivateCapacity(t *testing.T) {
	data := `/dev/fixture1 / btrfs rw
/dev/fixture1 /home btrfs rw
/dev/fixture1 /mnt/with\040space btrfs rw
proc /proc proc rw
/dev/fixture2 /boot vfat rw`
	reads := 0
	volumes := mountedVolumes(data, func(path string, stat *syscall.Statfs_t) error {
		reads++
		stat.Blocks, stat.Bfree, stat.Bavail, stat.Bsize = 100, 25, 20, 1024
		return nil
	})
	if reads != 2 || len(volumes) != 2 || !volumes[0].System || volumes[1].System ||
		volumes[0].Used != 75*1024 || volumes[0].Available != 20*1024 ||
		strings.Join(volumes[0].Paths, ",") != "/,/home,/mnt/with space" {
		t.Fatalf("%d reads, %+v", reads, volumes)
	}
	report, err := capacityReport()
	if err != nil {
		t.Fatal(err)
	}
	b, err := json.Marshal(report)
	if err != nil || strings.ContainsAny(string(b), "/") || strings.Contains(string(b), "device") || strings.Contains(string(b), "paths") {
		t.Fatalf("unexpected volume identifiers %s", b)
	}
}

func TestScanSkipsLinksAndRejectsChangedFiles(t *testing.T) {
	dir := t.TempDir()
	t.Setenv("HOME", dir)
	sub := filepath.Join(dir, "images")
	if err := os.Mkdir(sub, 0700); err != nil {
		t.Fatal(err)
	}
	file := filepath.Join(dir, "sample")
	if err := os.WriteFile(file, []byte(strings.Repeat("X", 8192)), 0600); err != nil {
		t.Fatal(err)
	}
	if err := os.Link(file, filepath.Join(sub, "linked")); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(dir, filepath.Join(sub, "recursive")); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, _, err := measureFolder(ctx, dir, nil); !errors.Is(err, context.Canceled) {
		t.Fatalf("cancel: %v", err)
	}
	app := NewApp()
	data, err := app.ScanFolder("one", "")
	if err != nil {
		t.Fatal(err)
	}
	info, _ := os.Stat(file)
	folder, _ := os.Stat(sub)
	want := uint64(info.Sys().(*syscall.Stat_t).Blocks+folder.Sys().(*syscall.Stat_t).Blocks) * 512
	if data.Skipped != 0 || data.Files != 2 || data.Entries != 2 || data.Bytes != want || data.Items[0].Bytes < data.Items[1].Bytes {
		t.Fatalf("%+v, want %d allocated", data, want)
	}
	bin := t.TempDir()
	t.Setenv("PATH", bin)
	if err := os.WriteFile(filepath.Join(bin, "gio"), []byte(`#!/bin/sh
[ "$1" = trash ] && [ "$2" = -- ] && [ "$3" = "$HOME/sample" ] && echo invoked > "$HOME/receipt"
`), 0700); err != nil {
		t.Fatal(err)
	}
	if err := app.TrashItem("one", dir); err == nil {
		t.Fatal("accepted the home folder")
	}
	inner, err := app.OpenScan("one", sub)
	if err != nil || len(inner.Items) != 1 || inner.Files != 1 {
		t.Fatalf("%+v %v", inner, err)
	}
	if _, err := app.OpenScan("one", filepath.Dir(dir)); err == nil {
		t.Fatal("opened a folder outside the scan")
	}
	if err := os.WriteFile(file, []byte("changed"), 0600); err != nil {
		t.Fatal(err)
	}
	if err := app.TrashItem("one", file); err == nil {
		t.Fatal("accepted a changed file")
	}
	if _, err := app.ScanFolder("two", dir); err != nil {
		t.Fatal(err)
	}
	if err := app.TrashItem("one", file); err == nil {
		t.Fatal("accepted a stale scan")
	}
	if _, err := os.Stat(filepath.Join(dir, "receipt")); !os.IsNotExist(err) {
		t.Fatal("gio was called early")
	}
	if err := app.TrashItem("two", file); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(filepath.Join(dir, "receipt")); err != nil {
		t.Fatal(err)
	}
	if err := app.TrashItem("two", file); err == nil {
		t.Fatal("trash action replayed")
	}
}

func TestScanBoundsAndOwnership(t *testing.T) {
	root := t.TempDir()
	t.Setenv("HOME", t.TempDir())
	for i := 0; i < 125; i++ {
		if err := os.WriteFile(filepath.Join(root, string(rune(0x4e00+i))), nil, 0600); err != nil {
			t.Fatal(err)
		}
	}
	app := NewApp()
	r, err := app.ScanFolder("one", root)
	if err != nil || r.Entries != 125 || len(r.Items) != 100 || len(app.scan.offered) != 0 {
		t.Fatalf("report entries %d, rows %d, actions %d, err %v", r.Entries, len(r.Items), len(app.scan.offered), err)
	}
}

func TestTrashKeepsAccountFolders(t *testing.T) {
	home := t.TempDir()
	for path, want := range map[string]bool{
		"Documents": false, "Documents/old": true, "project": true, ".config": false, ".config/app": false,
		".cache": false, ".cache/app": true, ".local/share/Trash/files/x": false,
	} {
		full := filepath.Join(home, path)
		if err := os.MkdirAll(full, 0700); err != nil {
			t.Fatal(err)
		}
		info, _ := os.Lstat(full)
		if got := trashable(home, full, info); got != want {
			t.Errorf("%s: %v", path, got)
		}
	}
}

func TestMountsBelow(t *testing.T) {
	info := `1 0 0:28 /@ / rw - btrfs /dev/a rw
2 1 0:28 /@home /home rw - btrfs /dev/a rw
3 1 0:4 / /proc rw - proc proc rw
4 2 8:1 / /home/me/USB\040disk rw - ext4 /dev/b rw
`
	same, other := mountsBelow("/", info)
	if len(same) != 1 || !same["/home"] || len(other) != 2 || !other["/proc"] || !other["/home/me/USB disk"] {
		t.Fatalf("%v %v", same, other)
	}
	if same, other = mountsBelow("/home/me", info); len(same) != 0 || len(other) != 1 {
		t.Fatalf("%v %v", same, other)
	}
}

// Trashing a folder keeps the totals right without another scan.
func TestScanForgets(t *testing.T) {
	home := t.TempDir()
	t.Setenv("HOME", home)
	for _, name := range []string{"a/b/one", "a/b/two", "a/three"} {
		full := filepath.Join(home, name)
		os.MkdirAll(filepath.Dir(full), 0700)
		if err := os.WriteFile(full, make([]byte, 20000), 0600); err != nil {
			t.Fatal(err)
		}
	}
	app := NewApp()
	before, err := app.ScanFolder("one", home)
	if err != nil {
		t.Fatal(err)
	}
	inner, _ := app.OpenScan("one", filepath.Join(home, "a"))
	app.scan.forget(filepath.Join(home, "a/b"), 0)
	os.RemoveAll(filepath.Join(home, "a/b"))
	after, err := app.OpenScan("one", home)
	if err != nil || before.Files != 3 || after.Files != 1 || after.Bytes+inner.Items[0].Bytes != before.Bytes {
		t.Fatalf("before %d in %d files, after %d in %d, %v", before.Bytes, before.Files, after.Bytes, after.Files, err)
	}
}
