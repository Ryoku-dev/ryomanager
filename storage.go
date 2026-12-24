package main

import (
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"syscall"

	"github.com/aethctl/ryomanager/i18n"
)

type Volume struct {
	Device    string   `json:"device,omitempty"`
	Disk      string   `json:"disk,omitempty"`
	Paths     []string `json:"paths,omitempty"`
	FS        string   `json:"fs"`
	System    bool     `json:"system"`
	Total     uint64   `json:"total"`
	Used      uint64   `json:"used"`
	Available uint64   `json:"available"`
}

var unescapeMount = strings.NewReplacer(`\040`, " ", `\011`, "\t", `\012`, "\n", `\134`, `\`)

func diskFor(device string) string {
	name := filepath.Base(device)
	path := filepath.Join("/sys/class/block", name)
	if _, err := os.Stat(filepath.Join(path, "partition")); err == nil {
		if actual, err := os.Readlink(path); err == nil {
			return filepath.Base(filepath.Dir(actual))
		}
	}
	return name
}

// Bind mounts and Btrfs subvolumes share the space of their backing device.
func mountedVolumes(data string, statfs func(string, *syscall.Statfs_t) error) []Volume {
	out := []Volume{}
	seen := map[string]int{}
	for _, line := range strings.Split(data, "\n") {
		f := strings.Fields(line)
		if len(f) < 3 || !strings.HasPrefix(f[0], "/dev/") {
			continue
		}
		device, path := unescapeMount.Replace(f[0]), unescapeMount.Replace(f[1])
		if strings.HasPrefix(device, "/dev/loop") {
			continue
		}
		if target, err := filepath.EvalSymlinks(device); err == nil {
			device = target
		}
		idx, ok := seen[device]
		if !ok {
			var stat syscall.Statfs_t
			if statfs(path, &stat) != nil || stat.Bsize <= 0 || stat.Blocks == 0 {
				continue
			}
			idx = len(out)
			seen[device] = idx
			size := uint64(stat.Bsize)
			out = append(out, Volume{Device: filepath.Base(device), Disk: diskFor(device), FS: f[2], Total: stat.Blocks * size, Used: safeDelta(stat.Blocks, stat.Bfree) * size, Available: min(stat.Bavail, stat.Bfree) * size})
		}
		v := &out[idx]
		if !slices.Contains(v.Paths, path) {
			v.Paths = append(v.Paths, path)
		}
		if path == "/" {
			v.System = true
		}
	}
	for i := range out {
		slices.Sort(out[i].Paths)
	}
	return out
}

func volumes() ([]Volume, error) {
	b, err := os.ReadFile("/proc/self/mounts")
	if err != nil {
		return nil, err
	}
	return mountedVolumes(string(b), syscall.Statfs), nil
}

func readMounts() map[string][]DiskMount {
	out := map[string][]DiskMount{}
	list, _ := volumes()
	for _, v := range list {
		for _, path := range v.Paths {
			out[v.Disk] = append(out[v.Disk], DiskMount{Path: path, FS: v.FS, Total: v.Total, Used: v.Used, System: path == "/"})
		}
	}
	return out
}

func capacityReport() ([]Volume, error) {
	list, err := volumes()
	for i := range list {
		list[i].Paths = nil
		list[i].Device = ""
		list[i].Disk = ""
	}
	return list, err
}

func openFolder(path string) error {
	if !filepath.IsAbs(path) {
		return errors.New(i18n.T("choose an absolute folder path"))
	}
	info, err := os.Stat(path)
	if err != nil {
		return err
	}
	if !info.IsDir() {
		return errors.New(i18n.T("this folder is no longer available"))
	}
	cmd := exec.Command("xdg-open", filepath.Clean(path))
	if err := cmd.Start(); err != nil {
		return err
	}
	go cmd.Wait()
	return nil
}

func (a *App) OpenFolder(path string) error { return openFolder(path) }
