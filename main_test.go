package main

import (
	"testing"

	"github.com/wailsapp/wails/v2/pkg/options/linux"
)

func TestWebKitRenderer(t *testing.T) {
	t.Setenv("RYOMANAGER_GPU", "")
	for _, dmabuf := range []string{"", "0", "1"} {
		t.Setenv("WEBKIT_DISABLE_DMABUF_RENDERER", dmabuf)
		if webviewGpuPolicy() != linux.WebviewGpuPolicyNever {
			t.Errorf("expected software rendering with WEBKIT_DISABLE_DMABUF_RENDERER=%q", dmabuf)
		}
	}

	t.Setenv("RYOMANAGER_GPU", "1")
	if webviewGpuPolicy() != linux.WebviewGpuPolicyAlways {
		t.Fatal("ignored the app-specific GPU opt-in")
	}
}
