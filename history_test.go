package main

import (
	"bytes"
	"database/sql"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"
)

func historyFixture(t *testing.T) (*App, *sql.DB) {
	t.Helper()
	t.Setenv("XDG_STATE_HOME", filepath.Join(t.TempDir(), "local state #1"))
	path, err := historyPath()
	if err != nil {
		t.Fatal(err)
	}
	db, err := openHistory(path, true)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { db.Close() })
	for _, file := range []string{path, filepath.Dir(path)} {
		stat, err := os.Stat(file)
		if err != nil || stat.Mode().Perm()&0077 != 0 {
			t.Fatalf("history must be private: %v %v", stat, err)
		}
	}
	a := NewApp()
	a.history.db = db
	return a, db
}

func recordSample(t *testing.T, db *sql.DB, at int64, cpu float64, mem uint64) {
	t.Helper()
	private := "/private/report"
	s := Snapshot{TimestampMS: at, CPU: CpuInfo{Usage: cpu}, Memory: MemoryInfo{Total: 100, Used: mem},
		Networks: []NetworkInfo{{Kind: "ethernet", TxRate: 100, RxRate: 50, IPv4: []string{"10.42.0.1"}}, {Kind: "loopback", TxRate: 900}},
		Groups: []ProcessGroup{{Members: []ProcessInfo{{PID: 42, Name: "editor", CPU: cpu, Memory: mem,
			User: "hidden-user", Command: "open --token=secret", Cwd: &private, Exe: &private, Windows: []WindowRef{{Title: "Confidential"}}}}}}}
	if err := saveFrame(db, s, []HistoryEvent{{Kind: "start", Label: "editor started"}}); err != nil {
		t.Fatal(err)
	}
}

func TestHistoryPeaksAreRealFrames(t *testing.T) {
	a, db := historyFixture(t)
	base := time.Now().Add(-2 * time.Minute).UnixMilli()
	step := samplePeriod.Milliseconds()
	recordSample(t, db, base, 5, 10)
	recordSample(t, db, base+step-1, 100, 100)
	recordSample(t, db, base+step, 98, 20)
	recordSample(t, db, base+2*step, 10, 93)
	recordSample(t, db, base+3*step, 1, 12)
	for metric, offset := range map[string]int64{"cpu": 1, "memory": 2} {
		report, err := timeline(db, "1h", metric, 3, 0)
		if err != nil {
			t.Fatal(err)
		}
		p := report.Points
		if len(p) != 3 || p[0].Time != base || p[1].Time != base+offset*step || p[2].Time != base+3*step || len(report.Events) != 4 || report.Events[0].Time != p[2].Time {
			t.Fatalf("incorrect %s timeline: %+v", metric, report)
		}
		frame, err := a.InspectFrame(p[1].Time)
		if err != nil || len(frame.Tasks) != 1 || frame.Tasks[0].CPU != p[1].CPU || float64(frame.Tasks[0].Memory) != p[1].Memory || p[1].Network != 150 || p[1].GPU != nil || p[1].Battery != nil {
			t.Fatalf("incorrect reading: %+v %v", frame, err)
		}
	}
	report, err := a.History("1h", "cpu", base+step)
	if err != nil || len(report.Points) != 2 || len(report.Events) != 2 {
		t.Fatalf("time window: %+v %v", report, err)
	}
	var out bytes.Buffer
	if err := cli([]string{"at", fmt.Sprint(base + step)}, &out); err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(out.String(), `"name":"editor"`) {
		t.Fatalf("no task: %s", out.String())
	}
	for _, private := range []string{"secret", "hidden-user", "/private", "Confidential", "10.42.0.1"} {
		if strings.Contains(out.String(), private) {
			t.Errorf("private data in history: %q", private)
		}
	}
}

func TestRecordingPauseRetentionAndClear(t *testing.T) {
	a, db := historyFixture(t)
	now := time.Now().UnixMilli()
	recordSample(t, db, now-retention.Milliseconds()-1, 1, 1)
	a.history.trim(now)
	recordSample(t, db, now-60000, 10, 20)
	if err := a.RecordHistory(false); err != nil {
		t.Fatal(err)
	}
	recordSample(t, db, now-30000, 20, 30)
	var out bytes.Buffer
	if err := cli([]string{"history"}, &out); err != nil || !strings.Contains(out.String(), `"recording":false`) {
		t.Fatalf("persist pause: %s %v", out.String(), err)
	}
	for _, want := range []int{1, 0} {
		for _, table := range []string{"samples", "leaders", "events"} {
			var count int
			if err := db.QueryRow("SELECT count(*) FROM " + table).Scan(&count); err != nil || count != want {
				t.Fatalf("%s: got %d want %d, %v", table, count, want, err)
			}
		}
		if want == 1 {
			if err := a.ClearHistory(); err != nil {
				t.Fatal(err)
			}
			recordSample(t, db, now-15000, 30, 40)
		}
	}
	if err := a.RecordHistory(true); err != nil {
		t.Fatal(err)
	}
	recordSample(t, db, now, 50, 60)
	if _, err := a.InspectFrame(now); err != nil {
		t.Fatal(err)
	}
	if _, err := a.InspectFrame(now - 60000); err == nil {
		t.Fatal("cleared sample reappeared")
	}
}

func TestHistoryEventsFollowAppLeadersAndThresholds(t *testing.T) {
	s := Snapshot{CPU: CpuInfo{Usage: 87}, Energy: EnergyInfo{Source: "AC"},
		Groups: []ProcessGroup{{Category: "apps", LeaderPID: 2, Members: []ProcessInfo{
			{Name: "helper", PID: 1, UID: uint32(os.Getuid())}, {Name: "editor", PID: 2, UID: uint32(os.Getuid())}}}}}
	first := observe(s)
	events := changes(nil, first, 1)
	if len(events) != 2 || !first.apps["editor"] || first.apps["helper"] {
		t.Fatalf("first observation: %+v %+v", first, events)
	}
	slices.Reverse(s.Groups[0].Members)
	if events = changes(&first, observe(s), 2); len(events) > 0 {
		t.Fatalf("duplicate warning or spurious app changes: %v", events)
	}
	s.Groups[0].Members[0].Name = "browser"
	s.Energy.Source = "Battery"
	events = changes(&first, observe(s), 3)
	for _, want := range []string{"start", "exit", "power"} {
		if !slices.ContainsFunc(events, func(e HistoryEvent) bool { return e.Kind == want && e.Time == 3 }) {
			t.Errorf("missing %s: %+v", want, events)
		}
	}
}

func TestHistoryQueryWithoutAppNeverCreatesStorage(t *testing.T) {
	t.Setenv("XDG_STATE_HOME", t.TempDir())
	if _, err := historyQuery([]string{"events"}); err == nil {
		t.Fatal("expected no history")
	}
	path, _ := historyPath()
	if _, err := os.Stat(filepath.Dir(path)); !os.IsNotExist(err) {
		t.Fatal("read-only query created state")
	}
}

func TestHourPeaksAndMissingReadings(t *testing.T) {
	a, db := historyFixture(t)
	base := time.Now().Add(-3 * time.Hour)
	hour := time.Date(base.Year(), base.Month(), base.Day(), base.Hour(), 0, 0, 0, base.Location()).UnixMilli()
	recordSample(t, db, hour, 30, 90)
	recordSample(t, db, hour+15000, 99, 40)
	recordSample(t, db, hour+3600000, 50, 60)
	points, err := a.HourlyPeaks("cpu")
	if err != nil || len(points) != 2 || points[0].Value != 99 || points[0].Time != hour+15000 || points[1].Time != hour+3600000 {
		t.Fatalf("hourly peaks: %v %v", points, err)
	}
	if points, err = a.HourlyPeaks("gpu"); err != nil || len(points) != 0 {
		t.Errorf("unavailable hardware: %v %v", points, err)
	}
	if _, err = a.HourlyPeaks("invalid"); err == nil {
		t.Fatal("invalid metric was accepted")
	}
	report, err := a.History("24h", "cpu", 0)
	if err != nil || !slices.ContainsFunc(report.Events, func(e HistoryEvent) bool { return e.Kind == "gap" && e.Time == hour+3600000 }) {
		t.Fatalf("missing gap: %v %v", report.Events, err)
	}
}

func TestCSVExportsRawMeasurementsWithinRange(t *testing.T) {
	_, db := historyFixture(t)
	now := time.Now().UnixMilli()
	recordSample(t, db, now-60000, 1, 0)
	recordSample(t, db, now-30000, 95, 50)
	recordSample(t, db, now, 65, 30)
	var out bytes.Buffer
	count, err := writeReadings(&out, db, now-30000, now)
	data := out.String()
	if err != nil || count != 2 || strings.Count(data, "\n") != 3 || !strings.Contains(data, ",95.00,50.00,0.00,150.00,,,,0") || strings.Contains(data, "editor") {
		t.Fatalf("export: %s %v", data, err)
	}
}
