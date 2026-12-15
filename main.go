package main

import (
	"embed"
	"fmt"
	"log"
	"os"
	"path/filepath"

	"github.com/wailsapp/wails/v2"
	"github.com/wailsapp/wails/v2/pkg/options"
	"github.com/wailsapp/wails/v2/pkg/options/assetserver"
	"github.com/wailsapp/wails/v2/pkg/options/linux"
	"github.com/wailsapp/wails/v2/pkg/runtime"
)

//go:embed all:frontend/dist
var assets embed.FS

func main() {
	page := startPage(os.Args[1:])
	if page == "" && len(os.Args) > 1 || filepath.Base(os.Args[0]) == "ryoku-manager" {
		if err := cli(os.Args[1:], os.Stdout); err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
		return
	}
	configureWebKit("/sys/module")
	app := NewApp()
	app.page = page
	single := &options.SingleInstanceLock{UniqueId: "dev.ryoku.ryomanager", OnSecondInstanceLaunch: app.reopen}
	if os.Getenv("devserver") != "" {
		single = nil
	}

	if err := wails.Run(&options.App{
		Title:     "RyoManager",
		Width:     1380,
		Height:    860,
		MinWidth:  680,
		MinHeight: 540,
		AssetServer: &assetserver.Options{
			Assets: assets,
		},
		SingleInstanceLock: single,

		OnStartup:  app.startup,
		OnShutdown: app.shutdown,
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

// WebKit can leave the whole window blank when importing DMA-BUFs on NVIDIA.
// Select its fallback before GTK starts, keeping explicit renderer choices.
func configureWebKit(modules string) {
	const key = "WEBKIT_DISABLE_DMABUF_RENDERER"
	if _, set := os.LookupEnv(key); set {
		return
	}
	if _, err := os.Stat(filepath.Join(modules, "nvidia_drm")); err == nil {
		_ = os.Setenv(key, "1")
	}
}

// startPage reads "--page storage/apps". The page itself checks the name.
func startPage(args []string) string {
	if len(args) == 2 && args[0] == "--page" {
		return args[1]
	}
	return ""
}

// reopen brings the running window forward when the app is started again.
func (a *App) reopen(second options.SecondInstanceData) {
	runtime.WindowUnminimise(a.ctx)
	runtime.Show(a.ctx)
	if page := startPage(second.Args); page != "" {
		runtime.EventsEmit(a.ctx, "page", page)
	}
}

func (a *App) StartPage() string { return a.page }
