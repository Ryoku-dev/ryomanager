package main

import (
	"cmp"
	"errors"
	"os"
	"slices"
	"strings"
	"sync"
	"time"

	"github.com/aethctl/ryomanager/i18n"
)

type appRecord struct {
	ID        string `json:"id"` // Ryoku catalogue key, including apps without a launcher
	DesktopID string `json:"desktop_id"`
	Name      string `json:"name"`
	Package   string `json:"package"`
	Source    string `json:"source"`
	Version   string `json:"version"`
	Latest    string `json:"latest"`
	Bytes     uint64 `json:"size_bytes"`
	Hidden    bool   `json:"no_display"`
	Installed bool   `json:"installed"`
	Update    bool   `json:"update"`
	Removable bool   `json:"removable"`
	Builtin   bool   `json:"builtin"`
	Checkout  bool   `json:"checkout"`
	Summary   string `json:"summary"`
	Comment   string `json:"comment"`
	About     string `json:"description"`
	Exec      string `json:"exec"`
	Icon      string `json:"icon"`
	// From Ryoku's own catalogue, not a package list.
	own bool
	// The computer needs it, so it has no Remove.
	part bool
}

// kind is the heading a row stands under.
func (r appRecord) kind() string {
	switch {
	case r.own:
		return "ryoku"
	case r.DesktopID != "":
		return "app"
	case r.builtIn():
		return "system"
	}
	return "tool"
}

type InstalledApp struct {
	Builtin   bool   `json:"builtin"`
	Key       string `json:"key"`
	Kind      string `json:"kind"`
	CanRemove bool   `json:"canRemove"`
	Summary   string `json:"summary"`
	Name      string `json:"name"`
	Package   string `json:"package"`
	Source    string `json:"source"`
	Version   string `json:"version"`
	Bytes     uint64 `json:"bytes"`
	Update    bool   `json:"update"`
}

type AppInventory struct {
	Apps    []InstalledApp `json:"apps"`
	Total   uint64         `json:"total"`
	Count   int            `json:"count"`
	Unknown int            `json:"unknown"`
	Updates int            `json:"updates"`
	Partial bool           `json:"partial"`
}

// The catalogue owns Ryoku apps. Count each installed package once even
// when it ships several launchers or is reported by both sources.
func inventory(ryoku, desktop, packages []appRecord) (AppInventory, map[string]appRecord) {
	out := AppInventory{Apps: []InstalledApp{}}
	known := map[string]appRecord{}
	seen := map[string]bool{}
	native := map[string]bool{}
	add := func(r appRecord, own bool) {
		launcher := strings.TrimSuffix(r.DesktopID, ".desktop")
		if r.Hidden || (!own && cmp.Or(launcher, r.Package) == "") {
			return
		}
		r.own = own
		if own {
			// Older catalogues only supplied a launcher name.
			r.ID = cmp.Or(r.ID, launcher)
			if r.ID == "" {
				return
			}
			r.Source = "Ryoku"
			if !r.Installed {
				// Not listed, but `ryoku-manager app install` can name it.
				if r.Package != "" {
					known[appKey(r)] = r
				}
				return
			}
			if r.Package != "" {
				native[r.Package] = true
			}
		} else if native[r.Package] && r.Source != "flatpak" {
			return
		}
		key := r.Source + "\x00" + cmp.Or(r.Package, launcher, r.ID)
		if seen[key] || launcher != "" && seen[launcher] {
			return
		}
		seen[key] = true
		if launcher != "" {
			seen[launcher] = true
		}
		known[appKey(r)] = r
		out.Apps = append(out.Apps, InstalledApp{Key: appKey(r), Kind: r.kind(), Builtin: r.builtIn(), CanRemove: r.canRemove(), Summary: cmp.Or(r.Summary, r.Comment, r.About), Name: cmp.Or(r.Name, r.Package, launcher, r.ID), Package: r.Package, Source: cmp.Or(r.Source, "Local"), Version: r.Version, Bytes: r.Bytes, Update: own && r.Update})
		out.Total += r.Bytes
		if r.Bytes == 0 {
			out.Unknown++
		}
		if own && r.Update {
			out.Updates++
		}
	}
	for _, r := range ryoku {
		add(r, true)
	}
	for _, r := range slices.Concat(desktop, packages) {
		add(r, false)
	}
	out.Count = len(out.Apps)
	slices.SortFunc(out.Apps, func(a, b InstalledApp) int {
		if a.Bytes != b.Bytes {
			return cmp.Compare(b.Bytes, a.Bytes)
		}
		return cmp.Compare(a.Name, b.Name)
	})
	return out, known
}

// A direct launch from Settings can read both package lists while the
// window starts. Share that one read with the page, never with a refresh.
func (a *App) preloadApplications() {
	initial := sync.OnceValues(a.loadApplications)
	a.apps.mu.Lock()
	a.apps.initial = initial
	a.apps.mu.Unlock()
	go initial()
}

func (a *App) Applications() (AppInventory, error) {
	a.apps.mu.Lock()
	initial := a.apps.initial
	a.apps.initial = nil
	a.apps.mu.Unlock()
	if initial != nil {
		return initial()
	}
	return a.loadApplications()
}

// RescanApplications reads everything again. gpk otherwise answers from its last
// scan, which can be days old and does not see what a root helper removed.
func (a *App) RescanApplications() (AppInventory, error) {
	return a.readApplications("-no-cache")
}

func (a *App) loadApplications() (AppInventory, error) {
	return a.readApplications()
}

func (a *App) readApplications(gpkFlags ...string) (AppInventory, error) {
	var desktop, list struct{ Data []appRecord }
	var catalogue struct{ Apps []appRecord }
	var gpkErr, listErr, ryokuErr error
	var facts systemFacts
	var wait sync.WaitGroup
	gpk := func(dest any, verb string) error {
		return readReportFor(time.Minute, dest, "gpk", append([]string{verb, "--json"}, gpkFlags...)...)
	}
	wait.Go(func() { gpkErr = gpk(&desktop, "apps") })
	wait.Go(func() { listErr = gpk(&list, "list") })
	wait.Go(func() { ryokuErr = readReport(&catalogue, "ryoku", "apps", "list", "--json") })
	wait.Go(func() { facts = readSystemFacts() })
	wait.Wait()
	if gpkErr != nil || len(desktop.Data) > 0 && !slices.ContainsFunc(desktop.Data, func(r appRecord) bool { return r.DesktopID != "" }) {
		desktop.Data = nil
	}
	if ryokuErr != nil {
		catalogue.Apps = nil
	}
	if desktop.Data == nil && catalogue.Apps == nil && len(list.Data) == 0 {
		return AppInventory{}, errors.New(i18n.T("neither gpk nor the Ryoku catalogue returned installed apps"))
	}
	home, _ := os.UserHomeDir()
	packages := tools(list.Data, facts, home)
	icons := map[string]string{}
	for _, rows := range [][]appRecord{desktop.Data, packages} {
		for i := range rows {
			r := &rows[i]
			r.part = r.systemPart(facts)
			if r.Source != "local" && r.Source != "flatpak" && !slices.Contains(languageSources, r.Source) {
				r.About = cmp.Or(r.About, facts.about[r.Package])
			}
			icons[strings.TrimSuffix(r.DesktopID, ".desktop")] = r.Icon
		}
	}
	for i := range catalogue.Apps {
		r := &catalogue.Apps[i]
		r.Icon = cmp.Or(r.Icon, icons[strings.TrimSuffix(r.DesktopID, ".desktop")])
	}
	result, known := inventory(catalogue.Apps, desktop.Data, packages)
	a.apps.mu.Lock()
	a.apps.known = known
	a.apps.mu.Unlock()
	result.Partial = desktop.Data == nil || catalogue.Apps == nil || listErr != nil
	return result, nil
}

// Local launchers can use an absolute path for the package or display name.
func (inv AppInventory) summary() AppInventory {
	inv.Apps = slices.Clone(inv.Apps[:min(25, len(inv.Apps))])
	for i := range inv.Apps {
		app := &inv.Apps[i]
		for _, label := range []*string{&app.Key, &app.Name, &app.Package, &app.Version, &app.Source, &app.Summary} {
			if strings.ContainsAny(*label, "/\\\r\n") {
				*label = ""
			}
		}
		app.Name = cmp.Or(app.Name, app.Package, i18n.T("Local application"))
	}
	return inv
}
