package main

import (
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestCatalogueKeysAndLaunchers(t *testing.T) {
	// A catalogue ID names the app to ryoku-host. Launcher names and package
	// names can both differ, and command-line apps have no launcher at all.
	var catalogue []appRecord
	if err := json.Unmarshal([]byte(`[
		{"id":"ryoni","name":"Ryoni","desktop_id":"ryoku-ryoni.desktop","package":"ryoni","installed":true,"removable":true,"size_bytes":10},
		{"id":"ryoport","name":"Ryoport","desktop_id":"dev.ryoku.ryoport.desktop","package":"ryoport","installed":true,"checkout":true,"update":true,"size_bytes":20},
		{"id":"prowl","name":"Prowl","package":"prowl-engine","installed":true,"removable":true,"size_bytes":30},
		{"id":"ryotunes","desktop_id":"ryotunes.desktop","package":"ryotunes"},
		{"desktop_id":"legacy.desktop","package":"legacy","installed":true,"removable":true}
	]`), &catalogue); err != nil {
		t.Fatal(err)
	}
	desktop := []appRecord{
		{DesktopID: "ryoku-ryoni", Source: "local", Name: "Extra Ryoni", Bytes: 10},
		{DesktopID: "other.desktop", Source: "pacman", Package: "prowl-engine", Bytes: 30},
	}
	got, known := inventory(catalogue, desktop, nil)
	if got.Count != 4 || got.Total != 60 || got.Updates != 1 || len(known) != 5 {
		t.Fatalf("inventory = %+v, keys = %+v", got, known)
	}
	if got.Apps[0].Key != "ryoku:prowl" || got.Apps[0].Name != "Prowl" || got.Apps[2].Name != "Ryoni" {
		t.Fatalf("unexpected names or keys: %+v", got.Apps)
	}
	for _, tc := range []struct{ id, verb, want string }{
		{"ryoni", "remove", "/usr/bin/pkexec /usr/bin/ryoku-host apps --stdin-cancel ryoku remove ryoni"},
		{"ryoport", "update", "ryoku apps checkout --stdin-cancel update ryoport"},
		{"prowl", "remove", "/usr/bin/pkexec /usr/bin/ryoku-host apps --stdin-cancel ryoku remove prowl"},
		{"ryotunes", "install", "/usr/bin/pkexec /usr/bin/ryoku-host apps --stdin-cancel ryoku install ryotunes"},
		{"legacy", "remove", "/usr/bin/pkexec /usr/bin/ryoku-host apps --stdin-cancel ryoku remove legacy"},
	} {
		args, err := known["ryoku:"+tc.id].command(tc.verb)
		if err != nil || strings.Join(args, " ") != tc.want {
			t.Errorf("%s %s: %q, %v", tc.verb, tc.id, args, err)
		}
	}
	data, cache := appFolders("/h", known["ryoku:ryoni"], map[string][]string{
		"/h/.config": {"Ryoni", "ryoku-ryoni", "other"}, "/h/.cache": {"ryoku-ryoni"},
	})
	if len(data) != 2 || len(cache) != 1 || cache[0] != "/h/.cache/ryoku-ryoni" {
		t.Fatalf("launcher folders: %v %v", data, cache)
	}
}

func TestInventoryDeduplicatesPackages(t *testing.T) {
	native := []appRecord{{DesktopID: "editor.desktop", Package: "editor", Installed: true, Update: true, Bytes: 25}, {DesktopID: "absent", Package: "absent", Bytes: 700}}
	desktop := []appRecord{
		{DesktopID: "editor", Source: "pacman", Package: "editor", Bytes: 25},
		{DesktopID: "paint", Package: "graphics", Bytes: 64, Source: "pacman"},
		{DesktopID: "photo", Package: "graphics", Bytes: 64, Source: "pacman"},
		{DesktopID: "internal", Hidden: true, Bytes: 100},
		{DesktopID: "personal", Name: "Personal", Source: "local"},
	}
	got, known := inventory(native, desktop, nil)
	if got.Count != 3 || got.Total != 89 || got.Unknown != 1 || got.Updates != 1 || got.Apps[0].Package != "graphics" || got.Apps[1].Source != "Ryoku" {
		t.Fatalf("%+v", got)
	}
	if known["ryoku:absent"].Package == "" || known["pacman:graphics"].Name != "" || len(known) != 4 {
		t.Fatal(known)
	}
}

func TestDesktopComponentsStayBuiltIn(t *testing.T) {
	for _, name := range []string{"ryostore", "ryomanager"} {
		for _, source := range []string{"catalogue", "launcher only", "package"} {
			var ryoku, desktop []appRecord
			switch source {
			case "catalogue":
				ryoku = []appRecord{{ID: name, DesktopID: name + ".desktop", Installed: true, Removable: true}}
			case "launcher only":
				ryoku = []appRecord{{DesktopID: name + ".desktop", Installed: true, Removable: true}}
			case "package":
				desktop = []appRecord{{DesktopID: name + ".desktop", Source: "pacman", Package: name}}
			}
			got, known := inventory(ryoku, desktop, nil)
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
[ "$1" = apps ] || exit 1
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
		{appRecord{Source: "npm", Package: "@scope/tool"}, "remove", "gpk remove -m npm --yes --events @scope/tool"},
		{appRecord{Source: "aur", Package: "crush-bin"}, "remove", "pkexec pacman -R --noconfirm -- crush-bin"},
		{appRecord{Source: "pacman", Package: "linux", part: true}, "remove", ""},
		{appRecord{Source: "maven", Package: "junit"}, "remove", ""},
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
	data, cache := appFolders("/h", appRecord{DesktopID: "code", Package: "code", Name: "Code"}, listing)
	if len(data) != 1 || data[0] != "/h/.config/Code" || len(cache) != 1 || cache[0] != "/h/.cache/code" {
		t.Fatal(data, cache)
	}
	if data, _ = appFolders("/h", appRecord{DesktopID: "org.x.Player.desktop", Package: "xplayer", Name: "X"}, listing); len(data) != 2 {
		t.Fatal(data)
	}
	if data, cache = appFolders("/h", appRecord{DesktopID: "fonts", Package: "icons", Name: ""}, listing); len(data)+len(cache) != 0 {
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
