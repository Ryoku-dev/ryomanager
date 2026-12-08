package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestDistroMark(t *testing.T) {
	root := t.TempDir()
	dir := filepath.Join(root, "icons", "hicolor", "scalable", "apps")
	if err := os.MkdirAll(dir, 0755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "nix-snowflake.svg"), []byte("<svg xmlns=\"http://www.w3.org/2000/svg\"/>"), 0644); err != nil {
		t.Fatal(err)
	}
	for _, release := range []string{"ID=nixos\nLOGO=\"nix-snowflake\"", "ID=nixos"} {
		if got := findDistroMark(release, []string{root}); !strings.HasPrefix(got, "data:image/svg+xml;base64,") {
			t.Fatalf("missing distro mark for %q", release)
		}
	}
	for _, release := range []string{"ID=unknown", "ID=unknown\nLOGO=../../nix-snowflake", "ID=*", ""} {
		if got := findDistroMark(release, []string{root}); got != "" {
			t.Fatalf("unexpected logo for %q", release)
		}
	}
}
