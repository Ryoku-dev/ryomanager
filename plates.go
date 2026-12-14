package main

import (
	"encoding/base64"
	"io"
	"os"
	"path/filepath"
)

// Use the same credited plates as Settings when the desktop supplies them.
func (a *App) Plate(about bool) string {
	name := "constantine-hand.jpg"
	if about {
		name = "farnese-atlas.jpg"
	}
	config, _ := os.UserConfigDir()
	for _, root := range []string{config, "/usr/share/ryoku/config"} {
		if root == "" {
			continue
		}
		f, err := os.Open(filepath.Join(root, "quickshell", "hub", "art", "plates", name))
		if err != nil {
			continue
		}
		data, err := io.ReadAll(io.LimitReader(f, 512<<10))
		f.Close()
		if err == nil {
			return "data:image/jpeg;base64," + base64.StdEncoding.EncodeToString(data)
		}
	}
	return ""
}
