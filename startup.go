package main

import (
	"bufio"
	"cmp"
	"os"
	"path/filepath"
	"strings"

	"github.com/aethctl/ryomanager/i18n"
)

type StartupEntry struct {
	File    string `json:"file"`
	Name    string `json:"name"`
	Source  string `json:"source"`
	Enabled bool   `json:"enabled"`
	// Made for another desktop, so no switch here can start it.
	Foreign bool `json:"foreign"`
}

func desktopStartup(path, source string) (StartupEntry, bool) {
	f, err := os.Open(path)
	if err != nil {
		return StartupEntry{}, false
	}
	defer f.Close()
	entry := StartupEntry{Source: source, Enabled: true}
	active := false
	scan := bufio.NewScanner(f)
	for scan.Scan() {
		line := strings.TrimSpace(scan.Text())
		if strings.HasPrefix(line, "[") {
			active = line == "[Desktop Entry]"
			continue
		}
		if !active {
			continue
		}
		k, v, ok := strings.Cut(line, "=")
		if !ok {
			continue
		}
		switch k {
		case "Name":
			entry.Name = v
		case "Hidden":
			if v == "true" {
				entry.Enabled = false
			}
		case "X-GNOME-Autostart-enabled":
			if v == "false" {
				entry.Enabled = false
			}
		case "OnlyShowIn", "NotShowIn":
			match := false
			for _, desktop := range strings.Split(os.Getenv("XDG_CURRENT_DESKTOP"), ":") {
				if desktop != "" && strings.Contains(";"+v+";", ";"+desktop+";") {
					match = true
				}
			}
			if match != (k == "OnlyShowIn") {
				entry.Enabled, entry.Foreign = false, true
			}
		}
	}
	if entry.Name == "" && !entry.Enabled {
		entry.Name = strings.TrimSuffix(filepath.Base(path), ".desktop")
	}
	return entry, entry.Name != "" && scan.Err() == nil
}

// Startup is the list commands and Ryoni read. Arguments can contain
// credentials, so a command is reduced to the program it runs.
func (a *App) Startup() []StartupEntry {
	report := a.StartupApps()
	entries := []StartupEntry{}
	for _, command := range report.Commands {
		fields := strings.Fields(command)
		name := i18n.T("Custom command")
		if len(fields) > 0 && !strings.ContainsAny(fields[0], "=\"'`$") {
			name = filepath.Base(fields[0])
		}
		entries = append(entries, StartupEntry{Name: name, Source: "Ryoku", Enabled: true})
	}
	return append(entries, report.Entries...)
}

// autostartFolders lists the account's own folder first. It wins over the others.
func autostartFolders() []string {
	config, _ := os.UserConfigDir()
	out := []string{}
	for _, dir := range append([]string{config}, filepath.SplitList(cmp.Or(os.Getenv("XDG_CONFIG_DIRS"), "/etc/xdg"))...) {
		if filepath.IsAbs(dir) {
			out = append(out, filepath.Join(dir, "autostart"))
		}
	}
	return out
}

func autostartEntries() []StartupEntry {
	entries := []StartupEntry{}
	seen := map[string]bool{}
	for i, base := range autostartFolders() {
		source := i18n.T("System")
		if i == 0 {
			source = i18n.T("User")
		}
		files, _ := os.ReadDir(base)
		for _, f := range files {
			if seen[f.Name()] || !strings.HasSuffix(f.Name(), ".desktop") {
				continue
			}
			seen[f.Name()] = true
			info, err := os.Stat(filepath.Join(base, f.Name()))
			if err != nil || !info.Mode().IsRegular() || info.Size() > 1<<20 {
				continue
			}
			if entry, ok := desktopStartup(filepath.Join(base, f.Name()), source); ok {
				entry.File = f.Name()
				entries = append(entries, entry)
			}
		}
	}
	return entries
}
