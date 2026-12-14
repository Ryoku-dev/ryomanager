package main

import (
	"errors"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"

	"github.com/wailsapp/wails/v2/pkg/runtime"
)

type Owner struct {
	PID       int    `json:"pid"`
	StartTime uint64 `json:"startTime"`
	Name      string `json:"name"`
}

// Access is limited by procfs. A missing owner does not mean an unused socket.
func visitHandles(includePaths bool, visit func(Owner, string)) error {
	entries, err := os.ReadDir("/proc")
	if err != nil {
		return err
	}
	for _, e := range entries {
		pid, err := strconv.Atoi(e.Name())
		if err != nil {
			continue
		}
		root := filepath.Join("/proc", e.Name())
		dir := filepath.Join(root, "fd")
		files, err := os.ReadDir(dir)
		if err != nil {
			continue
		}
		start, ok := processStartTime(pid)
		if !ok {
			continue
		}
		owner := Owner{pid, start, readString(filepath.Join(root, "comm"))}
		if includePaths {
			for _, name := range []string{"cwd", "exe"} {
				if target, err := os.Readlink(filepath.Join(root, name)); err == nil {
					visit(owner, target)
				}
			}
		}
		for _, file := range files {
			if path, err := os.Readlink(filepath.Join(dir, file.Name())); err == nil {
				visit(owner, path)
			}
		}
	}
	return nil
}

func (a *App) ChoosePath(folder bool) (string, error) {
	if folder {
		return runtime.OpenDirectoryDialog(a.ctx, runtime.OpenDialogOptions{Title: "Choose a folder"})
	}
	return runtime.OpenFileDialog(a.ctx, runtime.OpenDialogOptions{Title: "Find processes using a file"})
}

func (a *App) FileUsers(path string) ([]Owner, error) {
	if !filepath.IsAbs(path) {
		return nil, errors.New("choose a file or folder with an absolute path")
	}
	target, err := filepath.EvalSymlinks(path)
	if err != nil {
		return nil, err
	}
	stat, err := os.Stat(target)
	if err != nil {
		return nil, err
	}
	prefix := strings.TrimSuffix(target, "/") + "/"
	seen := map[int]bool{}
	owners := []Owner{}
	meta, _ := stat.Sys().(*syscall.Stat_t)
	aliases := !stat.IsDir() && meta != nil && meta.Nlink > 1
	err = visitHandles(true, func(o Owner, file string) {
		if seen[o.PID] || !filepath.IsAbs(file) {
			return
		}
		match := file == target || stat.IsDir() && strings.HasPrefix(file, prefix)
		if !match && aliases {
			if other, err := os.Stat(file); err == nil {
				match = os.SameFile(stat, other)
			}
		}
		if match {
			seen[o.PID] = true
			owners = append(owners, o)
		}
	})
	return owners, err
}
