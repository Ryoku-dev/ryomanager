package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestInventoryDeduplicatesPackages(t *testing.T) {
	native := []appRecord{{ID: "editor.desktop", Package: "editor", Installed: true, Update: true, Bytes: 25}, {ID: "absent", Package: "absent", Bytes: 700}}
	desktop := []appRecord{
		{ID: "editor", Source: "pacman", Package: "editor", Bytes: 25},
		{ID: "paint", Package: "graphics", Bytes: 64, Source: "pacman"},
		{ID: "photo", Package: "graphics", Bytes: 64, Source: "pacman"},
		{ID: "internal", Hidden: true, Bytes: 100},
		{ID: "personal", Name: "Personal", Source: "local"},
	}
	got, known := inventory(native, desktop)
	if got.Count != 3 || got.Total != 89 || got.Unknown != 1 || got.Updates != 1 || got.Apps[0].Package != "graphics" || got.Apps[1].Source != "Ryoku" {
		t.Fatalf("%+v", got)
	}
	if known["ryoku:absent"].Package == "" || known["pacman:graphics"].Name != "" || len(known) != 4 {
		t.Fatal(known)
	}
}

func TestDesktopComponentsStayBuiltIn(t *testing.T) {
	for _, name := range []string{"ryostore", "ryomanager"} {
		for _, catalogue := range []bool{false, true} {
			var ryoku, desktop []appRecord
			if catalogue {
				ryoku = []appRecord{{ID: name, Installed: true, Removable: true}}
			} else {
				desktop = []appRecord{{ID: name + ".desktop", Source: "pacman", Package: name}}
			}
			got, known := inventory(ryoku, desktop)
			if len(got.Apps) != 1 || !got.Apps[0].Builtin || got.Apps[0].CanRemove {
				t.Fatalf("%s: %+v", name, got)
			}
			if _, err := known[got.Apps[0].Key].command("remove"); err == nil {
				t.Fatalf("removal allowed for %s", name)
			}
		}
	}
}

func TestApplicationsUsesPreloadOnlyOnce(t *testing.T) {
	bin := t.TempDir()
	t.Setenv("PATH", bin)
	t.Setenv("LOG", filepath.Join(bin, "queries"))
	program := `#!/bin/sh
echo query >> "$LOG"
printf '{"data":[{"desktop_id":"app.desktop","name":"App","package":"app","source":"pacman"}]}'
`
	if err := os.WriteFile(filepath.Join(bin, "gpk"), []byte(program), 0700); err != nil {
		t.Fatal(err)
	}
	a := NewApp()
	a.preloadApplications()
	for i := 1; i <= 2; i++ {
		inv, err := a.Applications()
		if err != nil || inv.Count != 1 {
			t.Fatalf("read %d: %+v, %v", i, inv, err)
		}
		if _, err := a.record("pacman:app"); err != nil {
			t.Fatal(err)
		}
		log, err := os.ReadFile(os.Getenv("LOG"))
		if err != nil || string(log) != strings.Repeat("query\n", i) {
			t.Fatalf("read %d: queries = %q, %v", i, log, err)
		}
	}
}

func TestAppCommands(t *testing.T) {
	for _, c := range []struct {
		app  appRecord
		verb string
		want string
	}{
		{appRecord{Source: "pacman", Package: "mpv"}, "remove", "pkexec ryoku-host apps --stdin-cancel remove --manager pacman mpv"},
		{appRecord{Source: "flatpak", Package: "org.x.Y"}, "remove", "gpk remove -m flatpak --yes --events org.x.Y"},
		{appRecord{Source: "pacman", Package: "ryoku-desktop"}, "remove", ""},
		{appRecord{Source: "pacman", Package: "ryomanager"}, "remove", ""},
		{appRecord{Source: "local", Package: ""}, "remove", ""},
		{appRecord{Source: "pacman", Package: "--root"}, "remove", ""},
		{appRecord{Source: "pacman", Package: "mpv"}, "install", ""},
		{appRecord{ID: "ryotunes", own: true}, "install", "pkexec ryoku-host apps --stdin-cancel ryoku install ryotunes"},
		{appRecord{ID: "ryotunes", own: true, Installed: true}, "update", ""},
		{appRecord{ID: "ryostore", own: true, Installed: true, Removable: true, Builtin: true}, "remove", ""},
	} {
		args, err := c.app.command(c.verb)
		if got := strings.ReplaceAll(strings.Join(args, " "), "/usr/bin/", ""); got != c.want || (err != nil) != (c.want == "") {
			t.Errorf("%s %+v: %q %v", c.verb, c.app, got, err)
		}
	}
}

func TestAppFolders(t *testing.T) {
	listing := map[string][]string{
		"/h/.config": {"Code", "codex", "fonts"}, "/h/.cache": {"code", "Icons"}, "/h/.local/share": {"org.x.Player", "player"},
	}
	data, cache := appFolders("/h", appRecord{ID: "code", Package: "code", Name: "Code"}, listing)
	if len(data) != 1 || data[0] != "/h/.config/Code" || len(cache) != 1 || cache[0] != "/h/.cache/code" {
		t.Fatal(data, cache)
	}
	if data, _ = appFolders("/h", appRecord{ID: "org.x.Player.desktop", Package: "xplayer", Name: "X"}, listing); len(data) != 2 {
		t.Fatal(data)
	}
	if data, cache = appFolders("/h", appRecord{ID: "fonts", Package: "icons", Name: ""}, listing); len(data)+len(cache) != 0 {
		t.Fatal("matched a shared folder", data, cache)
	}
}

func TestPowerChangesRequireActiveProfileAndReadback(t *testing.T) {
	bin := t.TempDir()
	t.Setenv("PATH", bin)
	t.Setenv("MODE", filepath.Join(bin, "selected"))
	program := `#!/bin/sh
case "$*" in
 "powerprofiles state")
   profile=balanced
   if [ -e "$MODE" ]; then read -r profile < "$MODE"; fi
   printf '{"active_profile":"%s","profiles":["balanced","performance"]}' "$profile";;
 "powerprofiles set performance") echo performance > "$MODE";;
 "powerprofiles set balanced") exit 0;;
 *) echo unexpected > "$MODE";exit 3;;
esac
`
	if err := os.WriteFile(filepath.Join(bin, "ryoku-shell"), []byte(program), 0700); err != nil {
		t.Fatal(err)
	}
	app := NewApp()
	if app.OpenSettings("arbitrary") == nil {
		t.Fatal("accepted arbitrary settings route")
	}
	for _, change := range [][2]string{{"balanced", "power-saver"}, {"performance", "balanced"}, {"balanced", "--help"}} {
		if _, err := app.SetPowerProfile(change[0], change[1]); err == nil {
			t.Fatalf("accepted %v", change)
		}
	}
	if _, err := os.Stat(os.Getenv("MODE")); !os.IsNotExist(err) {
		t.Fatal("profile changed early")
	}
	got, err := app.SetPowerProfile("balanced", "performance")
	if err != nil || got.Active != "performance" {
		t.Fatalf("profile %v %v", got, err)
	}
	if _, err := app.SetPowerProfile("performance", "balanced"); err == nil {
		t.Fatal("reported success without readback")
	}
}

func TestAgentPackageSummary(t *testing.T) {
	inventory := AppInventory{Apps: make([]InstalledApp, 28)}
	inventory.Apps[0] = InstalledApp{Name: "/home/person/name", Package: "/home/person/example", Source: "local"}
	report := inventory.summary()
	if len(report.Apps) != 25 || report.Apps[0].Package != "" || report.Apps[0].Name != "Local application" || inventory.Apps[0].Package == "" {
		t.Fatal("package summary failed to limit or redact the report")
	}
}
