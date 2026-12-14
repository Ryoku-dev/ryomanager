package main

import (
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestStartupChanges(t *testing.T) {
	bin := t.TempDir()
	store := filepath.Join(bin, "store")
	t.Setenv("PATH", bin+":/usr/bin")
	t.Setenv("STORE", store)
	if err := os.WriteFile(store, []byte(`{"desktop":{"autostart":[{"command":"one","note":"kept"},{"command":"two"}],"env":[],"scale":1.3330000001},"wm":{}}`), 0600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(bin, "ryoku-hub"), []byte(`#!/bin/sh
case "$2" in get) cat "$STORE";; save) printf %s "$3" > "$STORE";; *) exit 3;; esac
`), 0700); err != nil {
		t.Fatal(err)
	}
	app := NewApp()
	if err := app.SaveStartupCommands([]string{"one"}, []string{"three"}); err == nil {
		t.Fatal("overwrote a list that changed elsewhere")
	}
	if err := app.SaveStartupCommands([]string{"one", "two"}, []string{"one", "a\nb"}); err == nil {
		t.Fatal("accepted a line break")
	}
	if err := app.SaveStartupCommands([]string{"one", "two"}, []string{"one", "three --flag"}); err != nil {
		t.Fatal(err)
	}
	if err := app.SaveVariables([]Variable{}, []Variable{{"1BAD", "x"}}); err == nil {
		t.Fatal("accepted a bad variable name")
	}
	if err := app.SaveVariables([]Variable{}, []Variable{{"EDITOR", "nvim"}}); err != nil {
		t.Fatal(err)
	}
	data, _ := os.ReadFile(store)
	if got := string(data); !strings.Contains(got, "1.3330000001") || !strings.Contains(got, `"note":"kept"`) || strings.Contains(got, "two") || !json.Valid(data) {
		t.Fatal(got)
	}
	if got := app.StartupApps(); !got.Editable || len(got.Commands) != 2 || got.Variables[0].Value != "nvim" {
		t.Fatalf("%+v", got)
	}
	if got := app.Startup(); got[1].Name != "three" {
		t.Fatalf("arguments left the app: %+v", got)
	}
}

func TestSetAutostartCopiesSystemEntries(t *testing.T) {
	home, system := t.TempDir(), t.TempDir()
	t.Setenv("XDG_CONFIG_HOME", home)
	t.Setenv("XDG_CONFIG_DIRS", system)
	original := "[Desktop Entry]\nName=Sync\nExec=sync\nX-GNOME-Autostart-enabled=true\n[Other]\nHidden=keep\n"
	os.Mkdir(filepath.Join(system, "autostart"), 0700)
	file := filepath.Join(system, "autostart/sync.desktop")
	if err := os.WriteFile(file, []byte(original), 0600); err != nil {
		t.Fatal(err)
	}
	app := NewApp()
	state := func() bool { return autostartEntries()[0].Enabled }
	for _, on := range []bool{false, true, false} {
		if err := app.SetAutostart("sync.desktop", on); err != nil || state() != on || len(autostartEntries()) != 1 {
			t.Fatalf("%v: %v %+v", on, err, autostartEntries())
		}
	}
	if kept, _ := os.ReadFile(file); string(kept) != original {
		t.Fatal("changed the system entry")
	}
	if copied, _ := os.ReadFile(filepath.Join(home, "autostart/sync.desktop")); !strings.Contains(string(copied), "[Other]\nHidden=keep") {
		t.Fatalf("%s", copied)
	}
	if app.SetAutostart("../sync.desktop", true) == nil {
		t.Fatal("left the autostart folder")
	}
}
