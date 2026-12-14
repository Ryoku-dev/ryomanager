package main

import (
	"database/sql"
	"encoding/csv"
	"errors"
	"fmt"
	"io"
	"os"
	"strconv"
	"time"

	"github.com/wailsapp/wails/v2/pkg/runtime"
)

func (a *App) ExportHistory(period string, end int64) (string, error) {
	start, until, err := historyWindow(period, end)
	if err != nil {
		return "", err
	}
	path, err := runtime.SaveFileDialog(a.ctx, runtime.SaveDialogOptions{
		Title:           "Save resource readings",
		DefaultFilename: "ryomanager-" + time.UnixMilli(until).Format("2006-01-02-150405") + ".csv",
		Filters:         []runtime.FileFilter{{DisplayName: "CSV files", Pattern: "*.csv"}},
	})
	if err != nil || path == "" {
		return "", err
	}
	dbPath, err := historyPath()
	if err != nil {
		return "", err
	}
	db, err := openHistory(dbPath, false)
	if err != nil {
		return "", err
	}
	defer db.Close()
	file, err := os.OpenFile(path, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0600)
	if errors.Is(err, os.ErrExist) {
		return "", errors.New("choose a new file name to save the readings")
	}
	if err != nil {
		return "", err
	}
	count, writeErr := writeReadings(file, db, start, until)
	if err = file.Close(); writeErr != nil || err != nil {
		os.Remove(path)
		return "", errors.Join(writeErr, err)
	}
	return fmt.Sprintf("Saved %d readings to %s", count, path), nil
}

// Export unaggregated measurements, omitting app names and free-form event text.
func writeReadings(w io.Writer, db *sql.DB, start, end int64) (int, error) {
	rows, err := db.Query("SELECT * FROM samples WHERE time BETWEEN ? AND ? ORDER BY time", start, end)
	if err != nil {
		return 0, err
	}
	defer rows.Close()
	out := csv.NewWriter(w)
	if err = out.Write([]string{"time_utc", "cpu_percent", "memory_percent", "disk_bytes_sec", "network_bytes_sec", "gpu_percent", "temperature_c", "battery_percent", "processes"}); err != nil {
		return 0, err
	}
	number := func(value *float64) string {
		if value == nil {
			return ""
		}
		return strconv.FormatFloat(*value, 'f', 2, 64)
	}
	count := 0
	for rows.Next() {
		r, err := readPoint(rows)
		if err != nil {
			return 0, err
		}
		if err = out.Write([]string{time.UnixMilli(r.Time).UTC().Format(time.RFC3339Nano), number(&r.CPU), number(&r.Memory), number(&r.Disk), number(&r.Network), number(r.GPU), number(r.Temperature), number(r.Battery), strconv.Itoa(r.Processes)}); err != nil {
			return 0, err
		}
		count++
	}
	if err = rows.Err(); err != nil {
		return 0, err
	}
	out.Flush()
	return count, out.Error()
}
