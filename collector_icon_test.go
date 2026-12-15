package main

import (
	"os"
	"path/filepath"
	"testing"
)

func TestAppIconResolvesOnRequest(t *testing.T) {
	home := t.TempDir()
	t.Setenv("HOME", home)
	apps := filepath.Join(home, ".local/share/applications")
	if err := os.MkdirAll(apps, 0755); err != nil {
		t.Fatal(err)
	}
	const icon = "ryomanager-test-lazy-icon"
	const entry = "[Desktop Entry]\nName=Test\nExec=ryomanager-test-lazy\nIcon=" + icon + "\n"
	if err := os.WriteFile(filepath.Join(apps, "test.desktop"), []byte(entry), 0644); err != nil {
		t.Fatal(err)
	}
	c := NewCollector()
	c.icons["app:test"] = scanDesktopEntries()["ryomanager-test-lazy"].icon
	if got := c.AppIcon("app:test"); got != nil {
		t.Fatal("unexpected icon before it was installed")
	}
	dir := filepath.Join(home, ".local/share/icons/hicolor/scalable/apps")
	if err := os.MkdirAll(dir, 0755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, icon+".svg"), []byte("<svg/>"), 0644); err != nil {
		t.Fatal(err)
	}
	if got := c.AppIcon("app:test"); got == nil || *got != "data:image/svg+xml;base64,PHN2Zy8+" {
		t.Fatal("failed to resolve the icon from the saved desktop entry")
	}
}
