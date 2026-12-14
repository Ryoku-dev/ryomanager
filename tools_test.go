package main

import (
	"bytes"
	"io"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
)

func TestRefusedCommands(t *testing.T) {
	t.Setenv("XDG_STATE_HOME", t.TempDir())
	for _, args := range []string{"storage /tmp", "apps remove", "activity 99", "power balanced", "update", "kill 2", "process -1", "processes status", "at 0", "services restart", "history 9h memory", "events 1h extra", "startup enable", "check-update --install", "connections now", "end-process 1", "app remove", "app remove nothing", "block-address 127.0.0.1", "charge-limit 20", "service enable example.service", "mount", "files /tmp"} {
		if err := cli(strings.Fields(args), io.Discard); err == nil {
			t.Errorf("accepted %s", args)
		}
	}
	a := NewApp()
	if err := a.ManageService("*.service", "start"); err == nil {
		t.Fatal("wildcard accepted")
	}
	if err := a.ManageService("example.service", "enable"); err == nil {
		t.Fatal("unsupported action accepted")
	}
}

func TestUserServiceActionsAndDescriptionPrivacy(t *testing.T) {
	dir := t.TempDir()
	t.Setenv("PATH", dir)
	body := `#!/bin/sh
case "$*" in
 "--user --no-pager --no-ask-password list-units --all --type=service --output=json")
  echo '[{"unit":"agent.service","active":"active","sub":"running","description":"secret"}]' ;;
 "--user --no-pager --no-ask-password restart -- agent.service") exit 0 ;;
 *) exit 2 ;;
esac`
	if err := os.WriteFile(filepath.Join(dir, "systemctl"), []byte(body), 0700); err != nil {
		t.Fatal(err)
	}
	var buf bytes.Buffer
	if err := cli([]string{"services", "user"}, &buf); err != nil || strings.Contains(buf.String(), "secret") || !strings.Contains(buf.String(), "agent.service") {
		t.Fatalf("%s %v", buf.String(), err)
	}
	a := NewApp()
	if err := a.ManageService("agent.service", "restart"); err != nil {
		t.Fatal(err)
	}
	if err := a.ManageService("missing.service", "restart"); err == nil {
		t.Fatal("accepted missing unit")
	}
}

func TestStartupEntriesRespectUserOverrides(t *testing.T) {
	root := t.TempDir()
	t.Setenv("XDG_CONFIG_HOME", filepath.Join(root, "user"))
	t.Setenv("XDG_CONFIG_DIRS", filepath.Join(root, "system"))
	t.Setenv("XDG_CURRENT_DESKTOP", "Example")
	t.Setenv("PATH", root)
	hub := `#!/bin/sh
echo '{"desktop":{"autostart":[{"command":"/opt/example --token=hidden"}]}}'`
	if err := os.WriteFile(filepath.Join(root, "ryoku-hub"), []byte(hub), 0700); err != nil {
		t.Fatal(err)
	}
	for name, fields := range map[string]string{
		"user/autostart/editor.desktop":   "Hidden=true",
		"system/autostart/editor.desktop": "Name=Editor",
		"system/autostart/mail.desktop":   "Name=Mail\nOnlyShowIn=Example;\n[Desktop Action Draft]\nName=Draft",
		"system/autostart/chat.desktop":   "Name=Chat\nNotShowIn=Example;",
	} {
		path := filepath.Join(root, name)
		if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(path, []byte("[Desktop Entry]\n"+fields), 0600); err != nil {
			t.Fatal(err)
		}
	}
	got := NewApp().Startup()
	want := []StartupEntry{
		{"", "example", "Ryoku", true, false}, {"editor.desktop", "editor", "User", false, false},
		{"chat.desktop", "Chat", "System", false, true}, {"mail.desktop", "Mail", "System", true, false},
	}
	if !slices.Equal(got, want) {
		t.Fatalf("got %v, want %v", got, want)
	}
}

func TestFileUsersResolvesFileAndFolder(t *testing.T) {
	dir := t.TempDir()
	f, err := os.CreateTemp(dir, "open")
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	link := filepath.Join(dir, "link")
	if err := os.Symlink(f.Name(), link); err != nil {
		t.Fatal(err)
	}
	hard := filepath.Join(dir, "alias")
	if err := os.Link(f.Name(), hard); err != nil {
		t.Fatal(err)
	}
	a := NewApp()
	for _, path := range []string{dir, link, hard} {
		owners, err := a.FileUsers(path)
		if err != nil || !slices.ContainsFunc(owners, func(o Owner) bool { return o.PID == os.Getpid() && o.StartTime != 0 }) {
			t.Fatalf("owner missing for %s: %v %v", path, owners, err)
		}
	}
	if _, err := a.FileUsers("relative"); err == nil {
		t.Fatal("accepted relative path")
	}
}

func TestSocketTables(t *testing.T) {
	c, id, ok := parseConnection("0: 0100007F:01BB 00000000:0000 0A 0:0 0:0 0 1000 0 156", "tcp")
	if !ok || c.State != "Listening" || id != "socket:[156]" || c.Local != "127.0.0.1:443" {
		t.Fatalf("%+v %s", c, id)
	}
	c, _, ok = parseConnection("0: 00000000000000000000000001000000:0035 00000000000000000000000000000000:0000 07 0:0 0:0 0 1000 0 155", "udp6")
	if !ok || c.State != "Bound" || c.Local != "[::1]:53" {
		t.Fatalf("%+v", c)
	}
	if _, _, ok := parseConnection("incomplete", "tcp"); ok {
		t.Fatal("accepted malformed line")
	}
}
