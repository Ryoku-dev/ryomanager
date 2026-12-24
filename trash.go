package main

import (
	"context"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"syscall"
	"time"

	"github.com/aethctl/ryomanager/i18n"
)

func homeFolder() (string, error) {
	home, err := os.UserHomeDir()
	if err != nil {
		return "", err
	}
	return filepath.EvalSymlinks(home)
}

func dataHome(home string) string {
	if dir := os.Getenv("XDG_DATA_HOME"); filepath.IsAbs(dir) {
		return dir
	}
	return filepath.Join(home, ".local/share")
}

// The folders every account starts with. Their contents can go, they stay.
var accountFolders = []string{"Desktop", "Documents", "Downloads", "Music", "Pictures", "Public", "Templates", "Videos", "Work"}

// trashable keeps to the user's own files. Hidden folders hold app settings, so
// only the caches among them can be moved as a whole.
func trashable(home, path string, info os.FileInfo) bool {
	meta, ok := info.Sys().(*syscall.Stat_t)
	if !ok || meta.Uid != uint32(os.Getuid()) || home == "" || !info.IsDir() && !info.Mode().IsRegular() {
		return false
	}
	rel, err := filepath.Rel(home, path)
	if err != nil || !filepath.IsLocal(rel) || rel == "." || strings.HasPrefix(path+"/", filepath.Join(dataHome(home), "Trash")+"/") {
		return false
	}
	if !info.IsDir() {
		return true
	}
	first, rest, deep := strings.Cut(rel, "/")
	if strings.HasPrefix(first, ".") {
		return first == ".cache" && deep && rest != ""
	}
	if !deep && slices.Contains(accountFolders, first) {
		return false
	}
	mountinfo, _ := os.ReadFile("/proc/self/mountinfo")
	same, other := mountsBelow(path, string(mountinfo))
	var above syscall.Stat_t
	return len(same)+len(other) == 0 && syscall.Lstat(filepath.Dir(path), &above) == nil && above.Dev == meta.Dev
}

// TrashItem moves something the last scan offered, if it is still the same file.
func (a *App) TrashItem(id, path string) error {
	s := &a.scan
	s.mu.Lock()
	before := s.offered[path]
	valid := id == s.id && before != nil
	if valid {
		delete(s.offered, path)
	}
	s.mu.Unlock()
	if !valid {
		return errors.New(i18n.T("scan this folder again before moving an item to Trash"))
	}
	current, err := os.Lstat(path)
	real, resolveErr := filepath.EvalSymlinks(path)
	if err != nil || resolveErr != nil || real != path || !os.SameFile(before, current) ||
		before.Sys().(*syscall.Stat_t).Ctim != current.Sys().(*syscall.Stat_t).Ctim {
		return errors.New(i18n.T("the item changed since the scan. Scan again to review it"))
	}
	if err := gio("trash", "--", path); err != nil {
		return fmt.Errorf(i18n.T("could not move the item to Trash. Check folder permissions and Trash support: %w"), err)
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.id == id && s.tree != nil {
		s.forget(path, uint64(max(0, before.Sys().(*syscall.Stat_t).Blocks))*512)
	}
	return nil
}

func gio(args ...string) error {
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
	defer cancel()
	return exec.CommandContext(ctx, "gio", args...).Run()
}

type TrashReport struct {
	Bytes uint64 `json:"bytes"`
	Items int    `json:"items"`
}

func (a *App) Trash() (TrashReport, error) {
	home, err := homeFolder()
	if err != nil {
		return TrashReport{}, err
	}
	dir := filepath.Join(dataHome(home), "Trash/files")
	entries, err := os.ReadDir(dir)
	if errors.Is(err, os.ErrNotExist) || err == nil && len(entries) == 0 {
		return TrashReport{}, nil
	}
	if err != nil {
		return TrashReport{}, err
	}
	tree, _, err := measureFolder(context.Background(), dir, nil)
	if err != nil {
		return TrashReport{}, err
	}
	return TrashReport{Bytes: tree.bytes, Items: len(entries)}, nil
}

func (a *App) EmptyTrash() error {
	if err := gio("trash", "--empty"); err != nil {
		return fmt.Errorf(i18n.T("Trash could not be emptied: %w"), err)
	}
	return nil
}
