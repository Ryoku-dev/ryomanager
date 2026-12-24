package main

import (
	"cmp"
	"context"
	"database/sql"
	"errors"
	"fmt"
	"os"
	"slices"
	"sync"
	"time"

	"github.com/aethctl/ryomanager/i18n"
)

type recorder struct {
	mu         sync.Mutex
	db         *sql.DB
	err        error
	lastSample int64
	lastWrite  int64
	lastTrim   int64
	previous   *observation
}

type observation struct {
	apps     map[string]bool
	warnings map[string]bool
	power    string
}

func observe(s Snapshot) observation {
	r := reading(s)
	o := observation{apps: map[string]bool{}, power: s.Energy.Source, warnings: map[string]bool{
		"CPU usage reached 85%":            r.CPU >= 85,
		"Memory usage reached 90%":         r.Memory >= 90,
		"GPU usage reached 90%":            r.GPU != nil && *r.GPU >= 90,
		"Network traffic reached 50 MiB/s": r.Network >= 50*1024*1024,
		"Disk activity reached 90%":        slices.ContainsFunc(s.Disks, func(d DiskInfo) bool { return d.ActivePercent >= 90 }),
		"A sensor reached 90 °C":           r.Temperature != nil && *r.Temperature >= 90,
		"Battery at or below 15%":          r.Battery != nil && *r.Battery <= 15,
	}}
	for _, g := range s.Groups {
		if g.Category != "apps" {
			continue
		}
		for _, p := range g.Members {
			if p.PID == g.LeaderPID && p.UID == uint32(os.Getuid()) && p.Name != "" && !p.KernelThread {
				o.apps[p.Name] = true
				break
			}
		}
	}
	return o
}

func changes(prev *observation, now observation, at int64) []HistoryEvent {
	events := []HistoryEvent{}
	add := func(kind, label string) { events = append(events, HistoryEvent{Time: at, Kind: kind, Label: label}) }
	if prev == nil {
		add("session", "Recording started")
	} else {
		if now.power != prev.power && now.power != "" {
			add("power", "Power source changed to "+now.power)
		}
		for app := range now.apps {
			if !prev.apps[app] {
				add("start", app+" started")
			}
		}
		for app := range prev.apps {
			if !now.apps[app] {
				add("exit", app+" exited")
			}
		}
	}
	for label, on := range now.warnings {
		if on && (prev == nil || !prev.warnings[label]) {
			add("warning", label)
		}
	}
	slices.SortFunc(events, func(a, b HistoryEvent) int { return cmp.Compare(a.Label, b.Label) })
	return events
}

func (a *App) startup(ctx context.Context) {
	a.ctx = ctx
	go a.watchDisks()
	if a.page == "apps" || a.page == "storage/apps" {
		a.preloadApplications()
	}
	r := &a.history
	path, err := historyPath()
	if err == nil {
		r.db, err = openHistory(path, true)
	}
	if err != nil {
		r.err = err
		return
	}
	r.trim(time.Now().UnixMilli())
	// Keep sampling when the window is minimized or the user chooses
	// a slow display refresh. Never start another collector or an external daemon.
	go func() {
		tick := time.NewTicker(samplePeriod)
		defer tick.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case now := <-tick.C:
				r.mu.Lock()
				idle := now.UnixMilli()-r.lastSample >= samplePeriod.Milliseconds()-1000
				r.mu.Unlock()
				if idle {
					a.Snapshot()
				}
			}
		}
	}()
}
func (a *App) shutdown(context.Context) {
	a.scan.stop("")
	r := &a.history
	if r.db != nil {
		r.db.Close()
	}
}

func (r *recorder) trim(at int64) {
	if _, err := r.db.Exec("DELETE FROM samples WHERE time < ?", at-retention.Milliseconds()); err != nil {
		r.err = err
		return
	}
	r.lastTrim = at
}

func (a *App) Snapshot() Snapshot {
	r := &a.history
	r.mu.Lock()
	defer r.mu.Unlock()
	s := a.collector.Snapshot()
	warm := r.lastSample != 0
	r.lastSample = s.TimestampMS
	if r.db == nil || !warm || s.TimestampMS-r.lastWrite < samplePeriod.Milliseconds() {
		return s
	}
	r.lastWrite = s.TimestampMS
	if s.TimestampMS-r.lastTrim >= time.Hour.Milliseconds() {
		r.trim(s.TimestampMS)
		if r.err != nil {
			return s
		}
	}
	var recording bool
	if r.err = r.db.QueryRow("SELECT recording FROM settings WHERE id=1").Scan(&recording); r.err != nil || !recording {
		r.previous = nil
		return s
	}
	current := observe(s)
	r.err = saveFrame(r.db, s, changes(r.previous, current, s.TimestampMS))
	if r.err == nil {
		r.previous = &current
	}
	return s
}

func (r *recorder) available() error {
	if r.db == nil {
		return fmt.Errorf(i18n.T("history unavailable: %v"), r.err)
	}
	return nil
}

func (a *App) History(period, metric string, end int64) (Timeline, error) {
	r := &a.history
	r.mu.Lock()
	defer r.mu.Unlock()
	if err := r.available(); err != nil {
		return Timeline{}, err
	}
	if r.err != nil {
		return Timeline{}, r.err
	}
	return timeline(r.db, period, metric, 500, end)
}

func (a *App) InspectFrame(at int64) (Frame, error) {
	r := &a.history
	if r.db == nil {
		return Frame{}, errors.New(i18n.T("history unavailable"))
	}
	return frameAt(r.db, at)
}

func (a *App) RecordHistory(enabled bool) error {
	r := &a.history
	r.mu.Lock()
	defer r.mu.Unlock()
	if err := r.available(); err != nil {
		return err
	}
	if _, err := r.db.Exec("UPDATE settings SET recording=? WHERE id=1", enabled); err != nil {
		return err
	}
	r.previous = nil
	r.lastWrite = 0
	r.err = nil
	return nil
}

func (a *App) ClearHistory() error {
	r := &a.history
	r.mu.Lock()
	defer r.mu.Unlock()
	if err := r.available(); err != nil {
		return err
	}
	if _, err := r.db.Exec("DELETE FROM samples"); err != nil {
		return err
	}
	r.previous = nil
	r.lastWrite = 0
	r.err = nil
	_, err := r.db.Exec("VACUUM")
	return err
}
