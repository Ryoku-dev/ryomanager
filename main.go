package main

import (
	"fmt"
	"os"
	"path/filepath"
	"runtime"
)

func init() {
	// Qt creates and runs its event loop on the initial OS thread.
	runtime.LockOSThread()
}

func main() {
	page := startPage(os.Args[1:])
	if page == "" && len(os.Args) > 1 || filepath.Base(os.Args[0]) == "ryoku-manager" {
		// The command line is read by scripts and agents, so it stays in English.
		os.Setenv("RYOKU_LANG", "en")
		if err := cli(os.Args[1:], os.Stdout); err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
		return
	}
	os.Exit(runWindow(page))
}

// startPage reads "--page storage/apps". The page itself checks the name.
func startPage(args []string) string {
	if len(args) == 2 && args[0] == "--page" {
		return args[1]
	}
	return ""
}
