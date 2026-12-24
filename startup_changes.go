package main

import (
	"bytes"
	"cmp"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"sync"
	"time"
	"unicode"

	"github.com/aethctl/ryomanager/i18n"
)

// Variable is exported to every app when the session starts.
type Variable struct {
	Key   string `json:"key"`
	Value string `json:"value"`
}

// StartupReport separates what Ryoku starts, which can be edited as a list,
// from the entries other apps left in the autostart folders.
type StartupReport struct {
	Editable  bool           `json:"editable"`
	Commands  []string       `json:"commands"`
	Variables []Variable     `json:"variables"`
	Entries   []StartupEntry `json:"entries"`
}

var startupLock sync.Mutex

// desktopSettings is the whole store Ryoku Settings saves. Numbers stay as they
// were written, so a save changes nothing but the list that was edited.
func desktopSettings() (map[string]any, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	defer cancel()
	data, err := exec.CommandContext(ctx, "ryoku-hub", "desktop", "get").Output()
	if err != nil {
		return nil, fmt.Errorf(i18n.T("Ryoku's desktop settings could not be read: %w"), err)
	}
	read := json.NewDecoder(bytes.NewReader(data))
	read.UseNumber()
	var store map[string]any
	if err := read.Decode(&store); err != nil {
		return nil, errors.New(i18n.T("Ryoku's desktop settings could not be read"))
	}
	return store, nil
}

func storeList(store map[string]any, key string) ([]map[string]any, bool) {
	desktop, _ := store["desktop"].(map[string]any)
	raw, ok := desktop[key].([]any)
	out := []map[string]any{}
	for _, item := range raw {
		if entry, isMap := item.(map[string]any); isMap {
			out = append(out, entry)
		}
	}
	return out, ok
}

func text(entry map[string]any, key string) string {
	value, _ := entry[key].(string)
	return value
}

func (a *App) StartupApps() StartupReport {
	report := StartupReport{Commands: []string{}, Variables: []Variable{}, Entries: autostartEntries()}
	store, err := desktopSettings()
	if err != nil {
		return report
	}
	commands, ok := storeList(store, "autostart")
	variables, _ := storeList(store, "env")
	report.Editable = ok
	for _, entry := range commands {
		report.Commands = append(report.Commands, text(entry, "command"))
	}
	for _, entry := range variables {
		report.Variables = append(report.Variables, Variable{text(entry, "key"), text(entry, "value")})
	}
	return report
}

// saveList replaces one list in the desktop store, if it still holds what the
// page was showing. Fields this app does not know stay with their entry.
func saveList(key string, same func([]map[string]any) bool, next func([]map[string]any) []map[string]any) error {
	startupLock.Lock()
	defer startupLock.Unlock()
	store, err := desktopSettings()
	if err != nil {
		return err
	}
	list, ok := storeList(store, key)
	if !ok {
		return errors.New(i18n.T("this window manager cannot do that at sign-in"))
	}
	if !same(list) {
		return errors.New(i18n.T("the list changed somewhere else. Refresh, then try again"))
	}
	store["desktop"].(map[string]any)[key] = next(list)
	data, err := json.Marshal(store)
	if err != nil {
		return err
	}
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	if out, err := exec.CommandContext(ctx, "ryoku-hub", "desktop", "save", string(data)).CombinedOutput(); err != nil {
		return fmt.Errorf(i18n.T("the window manager did not accept the change: %.300s"), cmp.Or(strings.TrimSpace(string(out)), err.Error()))
	}
	return nil
}

// reuse keeps the stored entry for a value that stayed and makes one for a new value.
func reuse(list []map[string]any, matches func(map[string]any) bool, fields map[string]any) map[string]any {
	entry := map[string]any{}
	if i := slices.IndexFunc(list, matches); i >= 0 {
		entry = list[i]
	}
	for key, value := range fields {
		entry[key] = value
	}
	return entry
}

func (a *App) SaveStartupCommands(before, after []string) error {
	for i, command := range after {
		after[i] = strings.TrimSpace(command)
		if after[i] == "" || strings.ContainsFunc(after[i], unicode.IsControl) {
			return errors.New(i18n.T("enter one command without line breaks"))
		}
	}
	return saveList("autostart", func(list []map[string]any) bool {
		return slices.EqualFunc(list, before, func(e map[string]any, command string) bool { return text(e, "command") == command })
	}, func(list []map[string]any) []map[string]any {
		out := []map[string]any{}
		for _, command := range after {
			out = append(out, reuse(list, func(e map[string]any) bool { return text(e, "command") == command }, map[string]any{"command": command}))
		}
		return out
	})
}

var variableName = regexp.MustCompile(`^[A-Za-z_][A-Za-z0-9_]*$`)

func (a *App) SaveVariables(before, after []Variable) error {
	seen := map[string]bool{}
	for _, v := range after {
		if !variableName.MatchString(v.Key) || seen[v.Key] {
			return errors.New(i18n.T("use a different name for each variable, made of letters, digits and underscores"))
		}
		if strings.ContainsFunc(v.Value, unicode.IsControl) {
			return errors.New(i18n.T("a value cannot contain line breaks"))
		}
		seen[v.Key] = true
	}
	return saveList("env", func(list []map[string]any) bool {
		return slices.EqualFunc(list, before, func(e map[string]any, v Variable) bool { return text(e, "key") == v.Key && text(e, "value") == v.Value })
	}, func(list []map[string]any) []map[string]any {
		out := []map[string]any{}
		for _, v := range after {
			out = append(out, reuse(list, func(e map[string]any) bool { return text(e, "key") == v.Key }, map[string]any{"key": v.Key, "value": v.Value}))
		}
		return out
	})
}

// SetAutostart turns one autostart entry on or off for this account. An entry
// that came with the system is copied first, so the original stays as it was.
func (a *App) SetAutostart(file string, enabled bool) error {
	startupLock.Lock()
	defer startupLock.Unlock()
	if file != filepath.Base(file) || !strings.HasSuffix(file, ".desktop") {
		return errors.New(i18n.T("that is not an autostart entry"))
	}
	dirs := autostartFolders()
	if len(dirs) == 0 {
		return errors.New(i18n.T("the account's settings folder is not available"))
	}
	for _, dir := range dirs {
		data, err := os.ReadFile(filepath.Join(dir, file))
		if errors.Is(err, os.ErrNotExist) {
			continue
		}
		if err != nil {
			return err
		}
		if err := os.MkdirAll(dirs[0], 0o755); err != nil {
			return err
		}
		target := filepath.Join(dirs[0], file)
		temp, err := os.CreateTemp(dirs[0], ".ryomanager-*")
		if err != nil {
			return err
		}
		defer os.Remove(temp.Name())
		_, err = temp.Write(switchEntry(data, enabled))
		if err = errors.Join(err, temp.Chmod(0o644), temp.Close()); err != nil {
			return err
		}
		return os.Rename(temp.Name(), target)
	}
	return errors.New(i18n.T("that entry is no longer there. Refresh the list"))
}

// switchEntry rewrites only the two keys that decide whether an entry starts.
func switchEntry(data []byte, enabled bool) []byte {
	out := []string{}
	active := false
	for line := range strings.Lines(string(data)) {
		line = strings.TrimRight(line, "\r\n")
		key, _, _ := strings.Cut(strings.TrimSpace(line), "=")
		if strings.HasPrefix(line, "[") {
			active = strings.TrimSpace(line) == "[Desktop Entry]"
		} else if active && (strings.TrimSpace(key) == "Hidden" || strings.TrimSpace(key) == "X-GNOME-Autostart-enabled") {
			continue
		}
		out = append(out, line)
		if active && strings.HasPrefix(line, "[") && !enabled {
			out = append(out, "Hidden=true")
		}
	}
	return []byte(strings.Join(out, "\n") + "\n")
}

type LaunchChoice struct {
	Name    string `json:"name"`
	Command string `json:"command"`
}

// LaunchChoices offers installed apps as commands, without the placeholders a
// launcher fills with files.
func (a *App) LaunchChoices() ([]LaunchChoice, error) {
	if _, err := a.Applications(); err != nil {
		return nil, err
	}
	a.apps.mu.Lock()
	defer a.apps.mu.Unlock()
	out := []LaunchChoice{}
	for _, r := range a.apps.known {
		fields := slices.DeleteFunc(strings.Fields(r.Exec), func(f string) bool { return len(f) == 2 && f[0] == '%' })
		if len(fields) > 0 {
			out = append(out, LaunchChoice{cmp.Or(r.Name, r.Package), strings.Join(fields, " ")})
		}
	}
	slices.SortFunc(out, func(x, y LaunchChoice) int {
		return cmp.Compare(strings.ToLower(x.Name), strings.ToLower(y.Name))
	})
	return out, nil
}
