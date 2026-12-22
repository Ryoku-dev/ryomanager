package main

import (
	"bytes"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
)

const pacmanInfo = `Name            : ryoku-desktop
Description     : The desktop
Depends On      : quickshell  sh  mesa>=25
Provides        : None

Name            : bash
Description     : The shell : of the system
Depends On      : None
Provides        : sh

Name            : mesa
Description     : Graphics
Depends On      : None
Provides        : None

Name            : quickshell
Description     : Draws the desktop
Depends On      : None
Provides        : None

Name            : ripgrep
Description     : Search through files
Depends On      : None
Provides        : None
`

func TestTheSystemsOwnPartsHaveNoRemove(t *testing.T) {
	facts := pacmanFacts(pacmanInfo)
	if facts.about["bash"] != "The shell : of the system" {
		t.Errorf("about bash = %q", facts.about["bash"])
	}
	for name, want := range map[string]bool{
		"bash": true, "mesa": true, "quickshell": true, // the desktop needs them
		"linux-zen": true, "nvidia-utils": true, "amd-ucode": true, "sddm": true, "glazepkg": true,
		"ripgrep": false, "linuxqq": false, "basecamp": false, "firefox": false,
	} {
		r := appRecord{Source: "pacman", Package: name}
		if r.part = r.systemPart(facts); r.part != want || r.canRemove() == want {
			t.Errorf("%s: part = %v, can remove = %v", name, r.part, r.canRemove())
		}
	}
}

func TestToolsLeavesOutWhatNobodyInstalled(t *testing.T) {
	home := t.TempDir()
	if err := os.MkdirAll(filepath.Join(home, ".local/lib/python3.14/site-packages/Yt_Dlp-1.0.dist-info"), 0o755); err != nil {
		t.Fatal(err)
	}
	got := []string{}
	for _, r := range tools([]appRecord{
		{Name: "ripgrep", Source: "pacman"}, {Name: "ruff", Source: "pipx"}, {Name: "ruff", Source: "local"},
		{Name: "yt-dlp", Source: "pip"}, {Name: "pyxdg", Source: "pip"}, {Name: "junit", Source: "maven"}, {Name: "claude", Source: "local"},
	}, systemFacts{}, home) {
		got = append(got, appKey(r))
	}
	if want := []string{"pacman:ripgrep", "pipx:ruff", "pip:yt-dlp", "local:claude"}; !slices.Equal(got, want) {
		t.Fatalf("got %v, want %v", got, want)
	}
}

func TestPackagesJoinTheAppsOnce(t *testing.T) {
	inv, _ := inventory(nil, []appRecord{{DesktopID: "gimp", Name: "GIMP", Package: "gimp", Source: "pacman", Comment: "Draw"}},
		[]appRecord{{Name: "gimp", Package: "gimp", Source: "pacman"}, {Name: "ripgrep", Package: "ripgrep", Source: "pacman", About: "Search"}, {Name: "linux", Package: "linux", Source: "pacman", part: true}})
	kinds := map[string]string{}
	for _, app := range inv.Apps {
		kinds[app.Name] = app.Kind + " " + app.Summary
	}
	if len(kinds) != 3 || kinds["GIMP"] != "app Draw" || kinds["ripgrep"] != "tool Search" || kinds["linux"] != "system " {
		t.Fatal(kinds)
	}
}

// gpk up to 0.7 removes Zen Browser with all of ~/.local/opt, and others with
// npm's or uv's whole folder. Neither the page nor the command line may run it.
func TestRemovalNeverTakesASharedFolder(t *testing.T) {
	home := t.TempDir()
	t.Setenv("PATH", home+":/usr/bin:/bin")
	t.Setenv("LOG", filepath.Join(home, "removed"))
	for _, dir := range []string{"opt/zen", "share/claude", "share/ryoku", "lib/node_modules", "share/oni-helper", "bin"} {
		if err := os.MkdirAll(filepath.Join(home, dir), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	for _, c := range []struct {
		name string
		plan []string
		safe bool
	}{
		{"Zen Browser", []string{"zen.desktop", "opt", "bin/zen"}, false},
		{"Zen Browser", []string{"zen.desktop", "opt/zen", "bin/zen"}, true},
		{"claude", []string{"bin/claude", "share/claude"}, true},
		{"opencode", []string{"bin/opencode", "lib/node_modules"}, false},
		{"node", []string{"bin/node", "lib/node_modules"}, false},
		{"Helper", []string{"helper.desktop", "share/oni-helper"}, false},
		{"Port", []string{"port.desktop", "share/ryoku"}, false},
		{"nothing", nil, false},
	} {
		args := []string{}
		for _, path := range c.plan {
			args = append(args, `"`+filepath.Join(home, path)+`"`)
		}
		script := `#!/bin/sh
case "$*" in *--yes*) echo "$*" >> "$LOG"; echo '{"event":"done","ok":true}'; exit;; esac
echo '{"data":{"steps":[{"command":["rm","-rf","--",` + strings.Join(args, ",") + `]}]}}'
`
		if err := os.WriteFile(filepath.Join(home, "gpk"), []byte(script), 0o755); err != nil {
			t.Fatal(err)
		}
		os.Remove(os.Getenv("LOG"))
		a := NewApp()
		a.apps.known = map[string]appRecord{"x": {Name: c.name, Package: c.name, Source: "local"}}
		plan, err := a.AppNeeds("x")
		if (err == nil) != c.safe || c.safe && len(plan.Files) != len(c.plan) {
			t.Errorf("%s %v: %+v, %v", c.name, c.plan, plan, err)
		}
		err = a.ChangeApp("x", "remove")
		if ran := exists(os.Getenv("LOG")); (err == nil) != c.safe || ran != c.safe {
			t.Errorf("%s %v: removed = %v, %v", c.name, c.plan, ran, err)
		}
	}
}

// claude, for one, unpacks each version into ~/.local/share/claude.
func TestAppInItsDataFolderCountsOnce(t *testing.T) {
	home := t.TempDir()
	t.Setenv("HOME", home)
	data := filepath.Join(home, ".local/share/thing")
	for _, dir := range []string{data, filepath.Join(home, ".local/bin")} {
		if err := os.MkdirAll(dir, 0o755); err != nil {
			t.Fatal(err)
		}
	}
	const mib = 1 << 20
	for name, size := range map[string]int{"thing-1.0": 2 * mib, "notes": mib} {
		if err := os.WriteFile(filepath.Join(data, name), bytes.Repeat([]byte{1}, size), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	if err := os.Symlink(filepath.Join(data, "thing-1.0"), filepath.Join(home, ".local/bin/thing")); err != nil {
		t.Fatal(err)
	}
	a := NewApp()
	a.apps.known = map[string]appRecord{"local:thing": {Name: "thing", Package: "thing", Source: "local", Bytes: 2 * mib}}
	use, err := a.AppData()
	if err != nil || len(use) != 1 || use[0].Data > mib+mib/2 {
		t.Fatalf("use = %+v, %v", use, err)
	}
}

func TestOpenStoreOpensItsWindow(t *testing.T) {
	bin := t.TempDir()
	t.Setenv("PATH", bin)
	// the Store's command line alone is no window
	if err := os.WriteFile(filepath.Join(bin, "ryostore"), []byte("#!/bin/sh\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	if NewApp().OpenStore() == nil {
		t.Fatal("opened the command line")
	}
	if err := os.WriteFile(filepath.Join(bin, "ryostore-app"), []byte("#!/bin/sh\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := NewApp().OpenStore(); err != nil {
		t.Fatal(err)
	}
}
