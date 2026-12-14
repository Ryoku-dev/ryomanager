package main

import (
	"cmp"
	"context"
	"errors"
	"os"
	"path/filepath"
	goruntime "runtime"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"time"
	"unicode/utf8"

	"github.com/wailsapp/wails/v2/pkg/runtime"
	"golang.org/x/sys/unix"
)

type FolderItem struct {
	Name      string `json:"name"`
	Directory bool   `json:"directory"`
	Bytes     uint64 `json:"bytes"`
	Files     int    `json:"files"`
	Skipped   int    `json:"skipped"`
	Modified  int64  `json:"modified"`
	CanTrash  bool   `json:"canTrash"`
}

type LargeFile struct {
	Path     string `json:"path"`
	Bytes    uint64 `json:"bytes"`
	Modified int64  `json:"modified"`
	CanTrash bool   `json:"canTrash"`
}

type FolderReport struct {
	Path    string       `json:"path"`
	Root    string       `json:"root"`
	Items   []FolderItem `json:"items"`
	Entries int          `json:"entries"`
	Skipped int          `json:"skipped"`
	Files   int          `json:"files"`
	Bytes   uint64       `json:"bytes"`
	Largest []LargeFile  `json:"largest"`
	// What the file system itself counts as used, when the whole volume was measured.
	Volume  uint64  `json:"volume"`
	Seconds float64 `json:"seconds"`
}

type ScanProgress struct {
	ID    string `json:"id"`
	Files int64  `json:"files"`
	Bytes uint64 `json:"bytes"`
	Path  string `json:"path"`
}

// scanNode is one folder. Files only add to the folder they are in, so a scan
// of millions of them stays small. Opening a folder lists its files again.
type scanNode struct {
	name     string
	parent   *scanNode
	children []*scanNode
	bytes    uint64
	files    int
	skipped  int
}

func (n *scanNode) path(root string) string {
	if n.parent == nil {
		return root
	}
	return filepath.Join(n.parent.path(root), n.name)
}

type folderScan struct {
	mu      sync.Mutex
	id      string
	cancel  context.CancelFunc
	root    string
	tree    *scanNode
	report  FolderReport
	offered map[string]os.FileInfo
}

func (s *folderScan) stop(id string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if id != "" && id != s.id {
		return
	}
	if s.cancel != nil {
		s.cancel()
	}
	s.offered, s.tree = nil, nil
	s.id = ""
}

func (a *App) CancelScan(id string) {
	if id != "" {
		a.scan.stop(id)
	}
}

const largestKept = 60

type walker struct {
	ctx  context.Context
	root string
	// Mounts of other file systems. Btrfs gives every subvolume its own device
	// number, so the number alone cannot tell them apart.
	other map[string]bool
	slots chan struct{}
	wait  sync.WaitGroup
	files atomic.Int64
	bytes atomic.Uint64
	at    atomic.Pointer[scanNode]

	mu      sync.Mutex
	links   map[[2]uint64]bool
	visited map[uint64]bool
	largest []LargeFile
	floor   atomic.Uint64
}

// mountsBelow sorts the mounts under root into those on its own file system
// and all the others.
func mountsBelow(root, mountinfo string) (same, other map[string]bool) {
	same, other = map[string]bool{}, map[string]bool{}
	type mount struct{ device, path string }
	list := []mount{}
	device, best := "", -1
	for line := range strings.Lines(mountinfo) {
		f := strings.Fields(line)
		if len(f) < 5 {
			continue
		}
		path := unescapeMount.Replace(f[4])
		list = append(list, mount{f[2], path})
		if rel, err := filepath.Rel(path, root); err == nil && filepath.IsLocal(rel) && len(path) >= best {
			device, best = f[2], len(path)
		}
	}
	for _, m := range list {
		if rel, err := filepath.Rel(root, m.path); err != nil || rel == "." || !filepath.IsLocal(rel) {
			continue
		}
		if m.device == device {
			same[m.path] = true
		} else {
			other[m.path] = true
		}
	}
	return same, other
}

func (w *walker) keepLarge(n *scanNode, name string, bytes uint64, modified int64) {
	w.mu.Lock()
	defer w.mu.Unlock()
	w.largest = append(w.largest, LargeFile{Path: filepath.Join(n.path(w.root), name), Bytes: bytes, Modified: modified})
	if len(w.largest) >= largestKept*4 {
		w.trimLargest()
	}
}

func (w *walker) trimLargest() {
	slices.SortFunc(w.largest, func(a, b LargeFile) int { return cmp.Compare(b.Bytes, a.Bytes) })
	if len(w.largest) > largestKept {
		w.largest = w.largest[:largestKept]
		w.floor.Store(w.largest[largestKept-1].Bytes)
	}
}

func allocated(st *unix.Stat_t) uint64 { return uint64(max(0, st.Blocks)) * 512 }

func (w *walker) walk(n *scanNode, path string, device uint64) {
	if w.ctx.Err() != nil {
		return
	}
	w.at.Store(n)
	fd, err := unix.Open(path, unix.O_RDONLY|unix.O_DIRECTORY|unix.O_NOFOLLOW|unix.O_CLOEXEC, 0)
	if err != nil {
		n.skipped++
		return
	}
	dir := os.NewFile(uintptr(fd), path)
	names, err := dir.Readdirnames(-1)
	if err != nil {
		n.skipped++
	}
	type next struct {
		node   *scanNode
		path   string
		device uint64
	}
	below := []next{}
	var bytes uint64
	for _, name := range names {
		var st unix.Stat_t
		if !utf8.ValidString(name) || unix.Fstatat(fd, name, &st, unix.AT_SYMLINK_NOFOLLOW) != nil {
			n.skipped++
			continue
		}
		switch st.Mode & unix.S_IFMT {
		case unix.S_IFDIR:
			child := filepath.Join(path, name)
			if w.other[child] {
				continue
			}
			if st.Dev != device {
				// Snapshots repeat files that are already counted.
				if name == ".snapshots" || !w.enter(st.Dev) {
					continue
				}
			}
			node := &scanNode{name: name, parent: n, bytes: allocated(&st)}
			bytes += node.bytes
			n.children = append(n.children, node)
			below = append(below, next{node, child, st.Dev})
		case unix.S_IFREG:
			n.files++
			if st.Nlink > 1 && !w.first(&st) {
				continue
			}
			size := allocated(&st)
			n.bytes += size
			bytes += size
			if size > 4*mebibyte && size > w.floor.Load() {
				w.keepLarge(n, name, size, st.Mtim.Sec*1000)
			}
		}
	}
	dir.Close()
	w.files.Add(int64(n.files))
	w.bytes.Add(bytes)
	for _, child := range below {
		select {
		case w.slots <- struct{}{}:
			w.wait.Go(func() {
				w.walk(child.node, child.path, child.device)
				<-w.slots
			})
		default:
			w.walk(child.node, child.path, child.device)
		}
	}
}

func (w *walker) first(st *unix.Stat_t) bool {
	w.mu.Lock()
	defer w.mu.Unlock()
	key := [2]uint64{st.Dev, st.Ino}
	seen := w.links[key]
	w.links[key] = true
	return !seen
}

func (w *walker) enter(device uint64) bool {
	w.mu.Lock()
	defer w.mu.Unlock()
	seen := w.visited[device]
	w.visited[device] = true
	return !seen
}

// sum turns what each folder holds itself into totals, children first.
func (n *scanNode) sum() {
	for _, child := range n.children {
		child.sum()
		n.bytes += child.bytes
		n.files += child.files
		n.skipped += child.skipped
	}
}

func measureFolder(ctx context.Context, path string, progress func(ScanProgress)) (*scanNode, []LargeFile, error) {
	var st unix.Stat_t
	if err := unix.Stat(path, &st); err != nil {
		return nil, nil, err
	}
	if probe, err := os.Open(path); err != nil {
		return nil, nil, err
	} else {
		probe.Close()
	}
	mountinfo, _ := os.ReadFile("/proc/self/mountinfo")
	w := &walker{ctx: ctx, root: path, links: map[[2]uint64]bool{}, visited: map[uint64]bool{st.Dev: true},
		slots: make(chan struct{}, 2*goruntime.NumCPU())}
	_, w.other = mountsBelow(path, string(mountinfo))
	root := &scanNode{name: filepath.Base(path)}
	done := make(chan struct{})
	if progress != nil {
		go func() {
			tick := time.NewTicker(120 * time.Millisecond)
			defer tick.Stop()
			for {
				select {
				case <-tick.C:
					if at := w.at.Load(); at != nil {
						progress(ScanProgress{Files: w.files.Load(), Bytes: w.bytes.Load(), Path: at.path(path)})
					}
				case <-done:
					return
				}
			}
		}()
	}
	w.walk(root, path, st.Dev)
	w.wait.Wait()
	close(done)
	if err := ctx.Err(); err != nil {
		return nil, nil, err
	}
	root.sum()
	w.trimLargest()
	return root, w.largest, nil
}

func (a *App) ScanFolder(id, path string) (FolderReport, error) {
	home, err := homeFolder()
	if err != nil {
		return FolderReport{}, err
	}
	if path == "" {
		path = home
	}
	if id == "" || !filepath.IsAbs(path) {
		return FolderReport{}, errors.New("choose a folder to scan")
	}
	path, err = filepath.EvalSymlinks(path)
	if err != nil {
		return FolderReport{}, err
	}
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	s := &a.scan
	s.mu.Lock()
	if s.cancel != nil {
		s.cancel()
	}
	s.id, s.cancel, s.offered, s.tree = id, cancel, nil, nil
	s.mu.Unlock()
	var progress func(ScanProgress)
	if a.ctx != nil {
		progress = func(p ScanProgress) {
			p.ID = id
			runtime.EventsEmit(a.ctx, "scan", p)
		}
	}
	began := time.Now()
	tree, largest, err := measureFolder(ctx, path, progress)
	if err != nil {
		return FolderReport{}, err
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if ctx.Err() != nil || s.id != id {
		return FolderReport{}, context.Canceled
	}
	s.root, s.tree = path, tree
	s.report = FolderReport{Root: path, Largest: largest, Seconds: time.Since(began).Seconds()}
	list, _ := volumes()
	for _, v := range list {
		if slices.Contains(v.Paths, path) && (path == "/" || len(v.Paths) == 1) {
			s.report.Volume = v.Used
		}
	}
	return s.view(home, path)
}

// OpenScan shows another folder of the last scan without measuring it again.
func (a *App) OpenScan(id, path string) (FolderReport, error) {
	home, err := homeFolder()
	if err != nil {
		return FolderReport{}, err
	}
	s := &a.scan
	s.mu.Lock()
	defer s.mu.Unlock()
	if id == "" || id != s.id || s.tree == nil {
		return FolderReport{}, errors.New("scan again to open this folder")
	}
	return s.view(home, path)
}

func (s *folderScan) find(path string) *scanNode {
	rel, err := filepath.Rel(s.root, path)
	if err != nil || !filepath.IsLocal(rel) {
		return nil
	}
	n := s.tree
	if rel == "." {
		return n
	}
	for name := range strings.SplitSeq(rel, "/") {
		i := slices.IndexFunc(n.children, func(c *scanNode) bool { return c.name == name })
		if i < 0 {
			return nil
		}
		n = n.children[i]
	}
	return n
}

func (s *folderScan) view(home, path string) (FolderReport, error) {
	n := s.find(path)
	if n == nil {
		return FolderReport{}, errors.New("that folder was not part of the scan")
	}
	out := s.report
	out.Path, out.Items = path, []FolderItem{}
	out.Bytes, out.Files, out.Skipped = n.bytes, n.files, n.skipped
	if s.offered == nil {
		s.offered = map[string]os.FileInfo{}
	}
	offer := func(full string) bool {
		info, err := os.Lstat(full)
		if err != nil || !trashable(home, full, info) {
			return false
		}
		s.offered[full] = info
		return true
	}
	folders := map[string]*scanNode{}
	for _, child := range n.children {
		folders[child.name] = child
	}
	entries, err := os.ReadDir(path)
	if err != nil {
		return FolderReport{}, err
	}
	for _, e := range entries {
		info, err := e.Info()
		if err != nil {
			continue
		}
		item := FolderItem{Name: e.Name(), Modified: info.ModTime().UnixMilli()}
		if child := folders[e.Name()]; child != nil && e.IsDir() {
			item.Directory, item.Bytes, item.Files, item.Skipped = true, child.bytes, child.files, child.skipped
		} else if meta, ok := info.Sys().(*syscall.Stat_t); ok && info.Mode().IsRegular() && utf8.ValidString(e.Name()) {
			item.Bytes, item.Files = uint64(max(0, meta.Blocks))*512, 1
		} else {
			continue
		}
		out.Items = append(out.Items, item)
	}
	out.Entries = len(out.Items)
	slices.SortFunc(out.Items, func(x, y FolderItem) int {
		return cmp.Or(cmp.Compare(y.Bytes, x.Bytes), cmp.Compare(x.Name, y.Name))
	})
	// Limit both the Wails reply and the set of files the user can act on.
	out.Items = out.Items[:min(100, len(out.Items))]
	for i := range out.Items {
		out.Items[i].CanTrash = offer(filepath.Join(path, out.Items[i].Name))
	}
	out.Largest = []LargeFile{}
	if path == s.root {
		for _, f := range s.report.Largest {
			if _, err := os.Lstat(f.Path); err == nil {
				f.CanTrash = offer(f.Path)
				out.Largest = append(out.Largest, f)
			}
		}
	}
	return out, nil
}

// forget takes a trashed item out of the totals above it.
func (s *folderScan) forget(path string, size uint64) {
	parent := s.find(filepath.Dir(path))
	if parent == nil {
		return
	}
	files := 1
	if i := slices.IndexFunc(parent.children, func(c *scanNode) bool { return c.name == filepath.Base(path) }); i >= 0 {
		size, files = parent.children[i].bytes, parent.children[i].files
		parent.children = slices.Delete(parent.children, i, i+1)
	}
	for n := parent; n != nil; n = n.parent {
		n.bytes -= min(n.bytes, size)
		n.files -= min(n.files, files)
	}
}
