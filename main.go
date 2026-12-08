package main

import (
	"embed"
	"log"
	"os"
	"strings"

	"github.com/wailsapp/wails/v2"
	"github.com/wailsapp/wails/v2/pkg/options"
	"github.com/wailsapp/wails/v2/pkg/options/assetserver"
	"github.com/wailsapp/wails/v2/pkg/options/linux"
)

//go:embed all:frontend/dist
var assets embed.FS

func main() {
	// Keep the WebKit rendering workaround local to Niri sessions.
	if os.Getenv("GDK_BACKEND") == "" && os.Getenv("DISPLAY") != "" && strings.EqualFold(os.Getenv("XDG_CURRENT_DESKTOP"), "niri") {
		_ = os.Setenv("GDK_BACKEND", "x11")
		if os.Getenv("WEBKIT_DISABLE_DMABUF_RENDERER") == "" {
			_ = os.Setenv("WEBKIT_DISABLE_DMABUF_RENDERER", "1")
		}
	}
	app := NewApp()

	if err := wails.Run(&options.App{
		Title:     "RyoManager",
		Width:     1380,
		Height:    860,
		MinWidth:  980,
		MinHeight: 640,
		AssetServer: &assetserver.Options{
			Assets: assets,
		},
		BackgroundColour: &options.RGBA{R: 9, G: 9, B: 10, A: 1},
		OnStartup:        app.startup,
		Linux: &linux.Options{
			WebviewGpuPolicy: linux.WebviewGpuPolicyAlways,
		},
		Bind: []interface{}{
			app,
		},
	}); err != nil {
		log.Fatal(err)
	}
}
