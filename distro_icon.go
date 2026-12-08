package main

import (
	"encoding/base64"
	"io"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
)

var distroIconName = regexp.MustCompile("^[a-zA-Z0-9][a-zA-Z0-9_.-]*$")
var distroMark = sync.OnceValue(func() string {
	data, err := os.ReadFile("/etc/os-release")
	if err != nil {
		data, _ = os.ReadFile("/usr/lib/os-release")
	}
	dirs := filepath.SplitList(os.Getenv("XDG_DATA_DIRS"))
	if len(dirs) == 0 {
		dirs = []string{"/usr/local/share", "/usr/share"}
	}
	dirs = append(dirs, "/run/current-system/sw/share", "/usr/share")
	return findDistroMark(string(data), dirs)
})

func findDistroMark(release string, dirs []string) string {
	fields := map[string]string{}
	for _, line := range strings.Split(release, "\n") {
		key, value, ok := strings.Cut(line, "=")
		if ok {
			fields[key] = strings.Trim(strings.TrimSpace(value), "\"'")
		}
	}
	id := fields["ID"]
	if !distroIconName.MatchString(id) {
		return ""
	}
	names := []string{fields["LOGO"]}
	switch id {
	case "nixos":
		names = append(names, "nix-snowflake", "nixos-logo")
	case "arch":
		names = append(names, "archlinux-logo", "archlinux")
	}
	names = append(names, "distributor-logo-"+id, id+"-logo", "start-here-"+id, id)
	for _, name := range names {
		if !distroIconName.MatchString(name) {
			continue
		}
		for _, dir := range dirs {
			for _, pattern := range []string{
				"icons/*/scalable/apps/", "icons/*/scalable/places/",
				"icons/*/symbolic/apps/", "icons/*/symbolic/places/",
				"icons/*/*/apps/", "icons/*/*/places/", "pixmaps/",
			} {
				for _, ext := range []string{".svg", ".png"} {
					paths, _ := filepath.Glob(filepath.Join(dir, pattern, name+ext))
					for _, path := range paths {
						if value := distroIconData(path, ext); value != "" {
							return value
						}
					}
				}
			}
		}
	}
	return ""
}

func distroIconData(path, ext string) string {
	info, err := os.Stat(path)
	if err != nil || !info.Mode().IsRegular() || info.Size() > 512<<10 {
		return ""
	}
	f, err := os.Open(path)
	if err != nil {
		return ""
	}
	defer f.Close()
	data, err := io.ReadAll(io.LimitReader(f, 512<<10+1))
	if err != nil || len(data) == 0 || len(data) > 512<<10 {
		return ""
	}
	mime := "image/png"
	if ext == ".svg" {
		mime = "image/svg+xml"
	}
	return "data:" + mime + ";base64," + base64.StdEncoding.EncodeToString(data)
}
