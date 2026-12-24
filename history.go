package main

import (
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"net/url"
	"os"
	"path/filepath"
	"slices"
	"time"

	_ "github.com/mattn/go-sqlite3"

	"github.com/aethctl/ryomanager/i18n"
)

const retention = 30 * 24 * time.Hour
const samplePeriod = 15 * time.Second

var historyRanges = map[string]time.Duration{
	"15m": 15 * time.Minute, "1h": time.Hour, "6h": 6 * time.Hour, "24h": 24 * time.Hour,
	"3d": 72 * time.Hour, "7d": 7 * 24 * time.Hour, "30d": retention,
}
var historyMetrics = []string{"cpu", "memory", "disk", "network", "gpu", "temperature", "battery", "processes"}

type Timeline struct {
	Recording bool           `json:"recording"`
	Points    []Reading      `json:"points"`
	Events    []HistoryEvent `json:"events"`
}
type HistoryEvent struct {
	Time  int64  `json:"time"`
	Kind  string `json:"kind"`
	Label string `json:"label"`
}
type Frame struct {
	Reading Reading       `json:"reading"`
	Tasks   []TaskReading `json:"tasks"`
}

func historyPath() (string, error) {
	root := os.Getenv("XDG_STATE_HOME")
	if !filepath.IsAbs(root) {
		home, err := os.UserHomeDir()
		if err != nil {
			return "", err
		}
		root = filepath.Join(home, ".local", "state")
	}
	return filepath.Join(root, "ryomanager", "history.db"), nil
}

func openHistory(path string, writable bool) (*sql.DB, error) {
	u := url.URL{Scheme: "file", Path: path, RawQuery: "mode=ro&_busy_timeout=2500"}
	if writable {
		if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
			return nil, err
		}
		f, err := os.OpenFile(path, os.O_CREATE|os.O_RDWR, 0600)
		if err != nil {
			return nil, err
		}
		f.Close()
		u.RawQuery = "mode=rw&_busy_timeout=2500&_journal_mode=WAL&_foreign_keys=on&_secure_delete=on"
	}
	db, err := sql.Open("sqlite3", u.String())
	if err != nil {
		return nil, err
	}
	db.SetMaxOpenConns(1)
	if writable {
		_, err = db.Exec(`CREATE TABLE IF NOT EXISTS settings(id INTEGER PRIMARY KEY, recording INTEGER NOT NULL);
   INSERT OR IGNORE INTO settings VALUES (1,1);
   CREATE TABLE IF NOT EXISTS samples(
    time INTEGER PRIMARY KEY,cpu REAL,memory REAL,disk REAL,network REAL,gpu REAL,temperature REAL,battery REAL,processes INTEGER);
   CREATE TABLE IF NOT EXISTS leaders(time INTEGER PRIMARY KEY REFERENCES samples(time) ON DELETE CASCADE, data BLOB NOT NULL);
   CREATE TABLE IF NOT EXISTS events(time INTEGER REFERENCES samples(time) ON DELETE CASCADE,kind TEXT,label TEXT);
   CREATE INDEX IF NOT EXISTS by_time ON events(time);`)
	} else {
		err = db.Ping()
	}
	if err != nil {
		db.Close()
		return nil, err
	}
	return db, nil
}

func saveFrame(db *sql.DB, s Snapshot, events []HistoryEvent) error {
	r := reading(s)
	data, err := json.Marshal(leaders(s))
	if err != nil {
		return err
	}
	tx, err := db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	// Multiple windows can share the journal. Only one writer wins each interval.
	result, err := tx.Exec(`INSERT INTO samples SELECT ?,?,?,?,?,?,?,?,? WHERE (SELECT recording FROM settings WHERE id=1)
 AND NOT EXISTS (SELECT 1 FROM samples WHERE time>?)`, r.Time, r.CPU, r.Memory, r.Disk, r.Network, r.GPU, r.Temperature, r.Battery, r.Processes, r.Time-samplePeriod.Milliseconds())
	if err != nil {
		return err
	}
	if n, _ := result.RowsAffected(); n == 0 {
		return nil
	}
	var gap sql.NullInt64
	if err = tx.QueryRow("SELECT ? - max(time) FROM samples WHERE time < ?", r.Time, r.Time).Scan(&gap); err != nil {
		return err
	}
	if gap.Valid && gap.Int64 > (3*samplePeriod).Milliseconds() {
		label := fmt.Sprintf("No readings for %s", (time.Duration(gap.Int64) * time.Millisecond).Round(time.Second))
		events = append(events, HistoryEvent{Time: r.Time, Kind: "gap", Label: label})
	}
	if _, err = tx.Exec("INSERT INTO leaders VALUES (?,?)", r.Time, data); err != nil {
		return err
	}
	for _, e := range events {
		if _, err = tx.Exec("INSERT INTO events VALUES (?,?,?)", r.Time, e.Kind, e.Label); err != nil {
			return err
		}
	}
	return tx.Commit()
}

func readPoint(row interface{ Scan(...any) error }) (Reading, error) {
	var r Reading
	err := row.Scan(&r.Time, &r.CPU, &r.Memory, &r.Disk, &r.Network, &r.GPU, &r.Temperature, &r.Battery, &r.Processes)
	return r, err
}

func frameAt(db *sql.DB, at int64) (Frame, error) {
	var f Frame
	if at < time.Now().Add(-retention).UnixMilli() {
		return f, errors.New(i18n.T("sample is outside the retained history"))
	}
	r, err := readPoint(db.QueryRow("SELECT * FROM samples WHERE time=?", at))
	if errors.Is(err, sql.ErrNoRows) {
		return f, errors.New(i18n.T("no sample at that time"))
	}
	if err != nil {
		return f, err
	}
	f.Reading = r
	var data []byte
	if err = db.QueryRow("SELECT data FROM leaders WHERE time=?", at).Scan(&data); err != nil {
		return f, err
	}
	err = json.Unmarshal(data, &f.Tasks)
	return f, err
}

func historyWindow(period string, end int64) (int64, int64, error) {
	duration, ok := historyRanges[period]
	if !ok || end < 0 {
		return 0, 0, errors.New("unknown history range")
	}
	now := time.Now()
	if end == 0 {
		end = now.UnixMilli()
	}
	start := max(end-duration.Milliseconds(), now.Add(-retention).UnixMilli())
	return start, min(end, now.UnixMilli()), nil
}

func timeline(db *sql.DB, period, metric string, buckets int, end int64) (Timeline, error) {
	result := Timeline{Points: []Reading{}, Events: []HistoryEvent{}}
	start, end, err := historyWindow(period, end)
	if err != nil {
		return result, err
	}
	duration := historyRanges[period]
	if !slices.Contains(historyMetrics, metric) || buckets < 3 {
		return result, errors.New("unknown history metric or resolution")
	}
	if err := db.QueryRow("SELECT recording FROM settings WHERE id=1").Scan(&result.Recording); err != nil {
		return result, err
	}
	// SQLite's single max() selects a real row from each time bucket, so a peak
	// always opens the processes sampled at that exact instant.
	query := fmt.Sprintf(`WITH ticks AS (
 SELECT time,max(coalesce(%s,-1)) FROM samples WHERE time BETWEEN ?1 AND ?2 GROUP BY (time-?1)/?3
 )
 SELECT * FROM samples WHERE time IN (
 SELECT time FROM ticks
 UNION SELECT min(time) FROM samples WHERE time BETWEEN ?1 AND ?2
 UNION SELECT max(time) FROM samples WHERE time BETWEEN ?1 AND ?2
 ) ORDER BY time`, metric)
	// Keep the first and last samples accessible even when neither is a peak.
	rows, err := db.Query(query, start, end, duration.Milliseconds()/int64(buckets-2)+1)
	if err != nil {
		return result, err
	}
	defer rows.Close()
	for rows.Next() {
		point, err := readPoint(rows)
		if err != nil {
			return result, err
		}
		result.Points = append(result.Points, point)
	}
	if err = rows.Err(); err != nil {
		return result, err
	}
	events, err := db.Query("SELECT time,kind,label FROM events WHERE time BETWEEN ? AND ? ORDER BY time DESC LIMIT 200", start, end)
	if err != nil {
		return result, err
	}
	defer events.Close()
	for events.Next() {
		var e HistoryEvent
		if err = events.Scan(&e.Time, &e.Kind, &e.Label); err != nil {
			return result, err
		}
		result.Events = append(result.Events, e)
	}
	return result, events.Err()
}

type HourPeak struct {
	Time  int64   `json:"time"`
	Value float64 `json:"value"`
}

// Preserve the original timestamp so the calendar can open the exact frame.
// UTC intervals keep both copies of an hour when clocks go back.
func (a *App) HourlyPeaks(metric string) ([]HourPeak, error) {
	r := &a.history
	if err := r.available(); err != nil {
		return nil, err
	}
	if !slices.Contains(historyMetrics, metric) {
		return nil, errors.New("unknown history metric")
	}
	now := time.Now()
	_, offset := now.Zone()
	query := fmt.Sprintf("SELECT time,max(%[1]s) FROM samples WHERE time BETWEEN ? AND ? AND %[1]s IS NOT NULL GROUP BY (time+?)/3600000 ORDER BY time", metric)
	rows, err := r.db.Query(query, now.Add(-retention).UnixMilli(), now.UnixMilli(), offset*1000)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	peaks := []HourPeak{}
	for rows.Next() {
		var p HourPeak
		if err := rows.Scan(&p.Time, &p.Value); err != nil {
			return nil, err
		}
		peaks = append(peaks, p)
	}
	return peaks, rows.Err()
}
