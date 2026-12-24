package main

import (
	"bufio"
	"cmp"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"syscall"

	"github.com/aethctl/ryomanager/i18n"
)

// AppJob is the one install, update or removal in progress, as the page shows it.
type AppJob struct {
	Key   string `json:"key"`
	Verb  string `json:"verb"`
	Name  string `json:"name"`
	Step  string `json:"step"`
	Done  uint64 `json:"done"`
	Total uint64 `json:"total"`
}

type appState struct {
	mu      sync.Mutex
	known   map[string]appRecord
	initial func() (AppInventory, error)
	job     *AppJob
	cancel  func()
}

func appKey(r appRecord) string {
	if r.own {
		return "ryoku:" + r.ID
	}
	return r.Source + ":" + cmp.Or(r.Package, strings.TrimSuffix(r.DesktopID, ".desktop"))
}

// Only these can take away again what they installed. For "local", what no
// package manager installed, gpk deletes the files that belong to it.
var removableSources = []string{"pacman", "dnf", "xbps", "aur", "flatpak", "nix", "brew", "am",
	"npm", "pnpm", "bun", "pip", "pipx", "uv", "cargo", "go", "gem", "mise", "composer", "local"}

// An older or partial catalogue may report a desktop component as a regular
// package. Apply the same policy to the inventory and the removal action.
func (r appRecord) builtIn() bool {
	return r.Builtin || r.part || r.Package == "ryoku-desktop" || r.Package == "ryomanager" || r.Package == "ryostore" ||
		r.own && (r.ID == "ryomanager" || r.ID == "ryostore")
}

func (r appRecord) canRemove() bool {
	if r.builtIn() {
		return false
	}
	if r.own {
		return r.Installed && r.Removable
	}
	// The system package list can arrive without the Ryoku catalogue.
	return r.Package != "" && !strings.HasPrefix(r.Package, "-") && !strings.HasPrefix(r.Package, "ryoku-") && slices.Contains(removableSources, r.Source)
}

// Root work goes through Ryoku's own package helper. It stops when its stdin closes.
func (r appRecord) command(verb string) ([]string, error) {
	host := []string{"/usr/bin/pkexec", "/usr/bin/ryoku-host", "apps", "--stdin-cancel"}
	if r.own {
		ok := verb == "install" && !r.Installed || verb == "update" && r.Update || verb == "remove" && r.canRemove()
		if !ok {
			return nil, errors.New(i18n.T("that app changed. Refresh the list, then try again"))
		}
		if r.ID == "ryoport" && r.Checkout {
			return []string{"ryoku", "apps", "checkout", "--stdin-cancel", verb, r.ID}, nil
		}
		return append(host, "ryoku", verb, r.ID), nil
	}
	if verb != "remove" || !r.canRemove() {
		return nil, errors.New(i18n.T("this app cannot be changed here"))
	}
	switch r.Source {
	case "pacman", "dnf", "xbps":
		return append(host, "remove", "--manager", r.Source, r.Package), nil
	case "aur":
		return []string{"/usr/bin/pkexec", "/usr/bin/pacman", "-R", "--noconfirm", "--", r.Package}, nil
	}
	return []string{"gpk", "remove", "-m", r.Source, "--yes", "--events", r.Package}, nil
}

func (a *App) record(key string) (appRecord, error) {
	a.apps.mu.Lock()
	defer a.apps.mu.Unlock()
	r, ok := a.apps.known[key]
	if !ok {
		return r, errors.New(i18n.T("that app is no longer listed. Refresh the list, then try again"))
	}
	return r, nil
}

type appEvent struct {
	Event string
	Steps []struct{ Name string }
	Index int
	Line  string
	Done  uint64
	Total uint64
	Error string
}

func (a *App) ChangeApp(key, verb string) error {
	r, err := a.record(key)
	if err != nil {
		return err
	}
	args, err := r.command(verb)
	if err != nil {
		return err
	}
	if r.Source == "local" {
		// The command line gets here without the page's question.
		if _, err := r.removal(); err != nil {
			return err
		}
	}
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	cmd := exec.Command(args[0], args[1:]...)
	if r.Source == "pip" {
		// Arch closes pip's door to the system. Only your own packages are listed.
		cmd.Env = append(os.Environ(), "PIP_BREAK_SYSTEM_PACKAGES=1")
	}
	stdin, err := cmd.StdinPipe()
	if err != nil {
		return err
	}
	stdout, err := cmd.StdoutPipe()
	if err != nil {
		return err
	}
	var stderr strings.Builder
	cmd.Stderr = &stderr

	s := &a.apps
	s.mu.Lock()
	if s.job != nil {
		s.mu.Unlock()
		return errors.New(i18n.T("another app change is still running"))
	}
	s.job = &AppJob{Key: key, Verb: verb, Name: r.Name}
	s.cancel = func() {
		cancel()
		stdin.Close()
		// A root helper cannot be signalled from here and reads its stdin instead.
		if filepath.Base(args[0]) != "pkexec" && cmd.Process != nil {
			_ = cmd.Process.Signal(syscall.SIGTERM)
		}
	}
	s.mu.Unlock()
	defer func() {
		s.mu.Lock()
		s.job, s.cancel = nil, nil
		s.mu.Unlock()
		a.emitJob()
	}()
	a.emitJob()
	if err := cmd.Start(); err != nil {
		return fmt.Errorf(i18n.T("the package tool could not be started. Update Ryoku, then try again: %w"), err)
	}
	reason := a.followJob(stdout)
	err = cmd.Wait()
	switch {
	case ctx.Err() != nil:
		return errors.New(i18n.T("stopped. A step that had already started may still finish"))
	case err == nil && reason == "":
		if r.own && verb != "remove" && (r.ID == "ryotunes" || r.ID == "ryoport") {
			_ = exec.Command("ryoku", "apps", "reconcile", r.ID).Run()
		}
		return nil
	case reason == "" && strings.HasSuffix(args[0], "pkexec") && (cmd.ProcessState.ExitCode() == 126 || cmd.ProcessState.ExitCode() == 127):
		return errors.New(i18n.T("the password prompt was closed or refused, so nothing changed"))
	}
	lines := strings.Split(strings.TrimSpace(stderr.String()), "\n")
	failed := i18n.T("%s could not be removed: %.300s")
	switch verb {
	case "update":
		failed = i18n.T("%s could not be updated: %.300s")
	case "install":
		failed = i18n.T("%s could not be installed: %.300s")
	}
	return fmt.Errorf(failed, r.Name, cmp.Or(reason, lines[len(lines)-1], i18n.T("the package tool gave no reason")))
}

// followJob reads the progress events gpk and ryoku-host print and returns the
// error they end with, if any.
func (a *App) followJob(out io.Reader) string {
	reason := ""
	steps := []string{}
	scan := bufio.NewScanner(out)
	scan.Buffer(nil, 1<<20)
	for scan.Scan() {
		var e appEvent
		if json.Unmarshal(scan.Bytes(), &e) != nil {
			continue
		}
		a.apps.mu.Lock()
		job := a.apps.job
		switch e.Event {
		case "plan":
			steps = steps[:0]
			for _, step := range e.Steps {
				steps = append(steps, step.Name)
			}
		case "step":
			job.Done, job.Total = 0, 0
			if e.Index >= 0 && e.Index < len(steps) {
				job.Step = steps[e.Index]
			}
		case "progress":
			job.Done, job.Total = min(e.Done, e.Total), e.Total
		case "done":
			reason = e.Error
		}
		a.apps.mu.Unlock()
		a.emitJob()
	}
	_, _ = io.Copy(io.Discard, out)
	return reason
}

func (a *App) emitJob() {
	if a.ctx != nil {
		emitEvent("app-job", a.AppJob())
	}
}

// AppJob returns the change in progress, so the page finds it again after a visit elsewhere.
func (a *App) AppJob() *AppJob {
	a.apps.mu.Lock()
	defer a.apps.mu.Unlock()
	if a.apps.job == nil {
		return nil
	}
	job := *a.apps.job
	return &job
}

func (a *App) CancelAppChange() {
	a.apps.mu.Lock()
	cancel := a.apps.cancel
	a.apps.mu.Unlock()
	if cancel != nil {
		cancel()
	}
}

// AppUse is what an app keeps in the home folder next to its package.
type AppUse struct {
	Key   string `json:"key"`
	Data  uint64 `json:"data"`
	Cache uint64 `json:"cache"`
}

// appFolders matches an app to its own folders by name. A guess would put
// another app's files in danger, so only whole names count.
func appFolders(home string, r appRecord, listing map[string][]string) (data, cache []string) {
	id := strings.TrimSuffix(r.DesktopID, ".desktop")
	if r.Source == "flatpak" {
		base := filepath.Join(home, ".var/app", r.Package)
		return []string{base}, []string{filepath.Join(base, "cache")}
	}
	names := []string{strings.ToLower(id), strings.ToLower(r.Package), strings.ToLower(strings.ReplaceAll(r.Name, " ", "")), strings.ToLower(strings.ReplaceAll(r.Name, " ", "-"))}
	if dot := strings.LastIndex(id, "."); strings.Count(id, ".") >= 2 {
		names = append(names, strings.ToLower(id[dot+1:]))
	}
	for dir, entries := range listing {
		for _, name := range entries {
			if !slices.Contains(names, strings.ToLower(name)) || slices.Contains(sharedFolders, strings.ToLower(name)) {
				continue
			}
			if filepath.Base(dir) == ".cache" {
				cache = append(cache, filepath.Join(dir, name))
			} else {
				data = append(data, filepath.Join(dir, name))
			}
		}
	}
	return data, cache
}

// Folders that belong to the desktop, whatever an app happens to be called.
var sharedFolders = []string{"", "applications", "autostart", "fontconfig", "fonts", "gtk-3.0", "gtk-4.0", "icons", "mime", "quickshell", "ryoku", "systemd", "themes", "thumbnails", "trash"}

func homeListing(home string) map[string][]string {
	out := map[string][]string{}
	for _, dir := range []string{".config", ".cache", ".local/share", ".local/state"} {
		full := filepath.Join(home, dir)
		entries, _ := os.ReadDir(full)
		for _, e := range entries {
			if e.IsDir() {
				out[full] = append(out[full], e.Name())
			}
		}
	}
	return out
}

// AppData measures the folders of every listed app. It runs after the list is
// shown, since a large cache takes a moment to read.
func (a *App) AppData() ([]AppUse, error) {
	home, err := homeFolder()
	if err != nil {
		return nil, err
	}
	a.apps.mu.Lock()
	known := make(map[string]appRecord, len(a.apps.known))
	for key, r := range a.apps.known {
		if r.kind() != "system" {
			known[key] = r
		}
	}
	a.apps.mu.Unlock()
	listing := homeListing(home)
	out := []AppUse{}
	for key, r := range known {
		data, cache := appFolders(home, r, listing)
		use := AppUse{Key: key, Data: folderBytes(data), Cache: folderBytes(cache)}
		if r.Source == "flatpak" {
			use.Data -= min(use.Data, use.Cache)
		}
		// Some install scripts keep the program itself in its data folder.
		if r.Source == "local" && insideAny(filepath.Join(home, ".local/bin", r.Name), data) {
			use.Data -= min(use.Data, r.Bytes)
		}
		if use.Data+use.Cache > 0 {
			out = append(out, use)
		}
	}
	return out, nil
}

func insideAny(program string, folders []string) bool {
	program, err := filepath.EvalSymlinks(program)
	return err == nil && slices.ContainsFunc(folders, func(dir string) bool {
		dir, err := filepath.EvalSymlinks(dir)
		return err == nil && strings.HasPrefix(program, dir+"/")
	})
}

func folderBytes(paths []string) uint64 {
	var total uint64
	for _, path := range paths {
		if tree, _, err := measureFolder(context.Background(), path, nil); err == nil {
			total += tree.bytes
		}
	}
	return total
}

// ClearAppCache deletes what an app can download or build again.
func (a *App) ClearAppCache(key string) error {
	r, err := a.record(key)
	if err != nil {
		return err
	}
	home, err := homeFolder()
	if err != nil {
		return err
	}
	_, cache := appFolders(home, r, homeListing(home))
	for _, dir := range cache {
		entries, readErr := os.ReadDir(dir)
		if errors.Is(readErr, os.ErrNotExist) {
			continue
		}
		err = errors.Join(err, readErr)
		for _, e := range entries {
			err = errors.Join(err, os.RemoveAll(filepath.Join(dir, e.Name())))
		}
	}
	if err != nil {
		return fmt.Errorf(i18n.T("some of the cache could not be deleted. Close %s, then try again: %w"), r.Name, err)
	}
	return nil
}
