package main

import (
	"os"
	"path/filepath"
	"testing"
)

func TestWebKitRenderer(t *testing.T) {
	const key = "WEBKIT_DISABLE_DMABUF_RENDERER"
	modules := t.TempDir()
	t.Setenv(key, "0")
	if err := os.Unsetenv(key); err != nil {
		t.Fatal(err)
	}
	configureWebKit(modules)
	if _, set := os.LookupEnv(key); set {
		t.Fatal("changed the renderer without the NVIDIA driver")
	}

	if err := os.Mkdir(filepath.Join(modules, "nvidia_drm"), 0755); err != nil {
		t.Fatal(err)
	}
	configureWebKit(modules)
	if got := os.Getenv(key); got != "1" {
		t.Fatalf("NVIDIA default = %q, want 1", got)
	}

	t.Setenv(key, "0")
	configureWebKit(modules)
	if got := os.Getenv(key); got != "0" {
		t.Fatalf("overrode the user's renderer setting with %q", got)
	}
}
