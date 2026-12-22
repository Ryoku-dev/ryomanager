package main

import (
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"slices"
	"strconv"
	"time"
)

const usage = `RyoManager · local system manager

  ryomanager                         Open the desktop app
  ryomanager --page <page>           Open it on a page, such as storage/drives
  ryoku-manager --version            Show the running build
  ryoku-manager status               Live CPU, memory, disk, network, GPU and power
  ryoku-manager processes [sort]     Top 25 processes by cpu, memory or disk
  ryoku-manager process <pid>        Inspect one current process
  ryoku-manager history [range] [metric] [end-ms]
                                     Peak samples in up to 96 time buckets
  ryoku-manager events [range]       Recent app, resource and power events
  ryoku-manager at <time-ms>         Resources and busiest tasks at a saved time
  ryoku-manager services [user|system]
                                     Loaded services in the selected scope
  ryoku-manager startup              Ryoku and XDG sign-in entries
  ryoku-manager storage              Mounted volumes and available bytes, without paths
  ryoku-manager apps                 Known app sizes and 25 largest packages
  ryoku-manager power                Current profiles, charge limit and PCIe policy
  ryoku-manager activity             Daily powered-on hours in the last 14 days
  ryoku-manager drives               Drives, volumes and unallocated space
  ryoku-manager connections          Connections that look suspicious, and why
  ryoku-manager check-update         Check the installed Ryoku package

Ranges: 15m, 1h, 6h, 24h (default), 3d, 7d, 30d.
Metrics: cpu (default), memory, disk, network, gpu, temperature, battery, processes.
These only read, and print JSON. Times are Unix milliseconds, memory is bytes, rates are bytes/s,
and temperature is Celsius. A process can use 100% CPU per logical core.
Use the time from history or events for at. Recording runs with the desktop app.
`

func cli(args []string, out io.Writer) error {
	if len(args) == 0 || len(args) == 1 && slices.Contains([]string{"-h", "--help", "help"}, args[0]) {
		_, err := io.WriteString(out, usage+changeUsage)
		return err
	}
	app := NewApp()
	if len(args) == 1 && (args[0] == "--version" || args[0] == "version") {
		_, err := fmt.Fprintln(out, "RyoManager", app.Version())
		return err
	}
	result, ok, err := change(app, args)
	if !ok {
		result, err = query(app, args)
	}
	if err != nil {
		return err
	}
	return json.NewEncoder(out).Encode(result)
}

func query(a *App, args []string) (any, error) {
	invalid := errors.New("invalid command or arguments. See ryoku-manager --help")
	switch args[0] {
	case "status", "processes", "process":
		sortBy := "cpu"
		pid := 0
		var err error
		switch args[0] {
		case "status":
			if len(args) != 1 {
				return nil, invalid
			}
		case "process":
			if len(args) != 2 {
				return nil, invalid
			}
			if pid, err = strconv.Atoi(args[1]); err != nil || pid < 1 {
				return nil, invalid
			}
		case "processes":
			if len(args) > 2 {
				return nil, invalid
			}
			if len(args) == 2 {
				sortBy = args[1]
			}
			if !slices.Contains([]string{"cpu", "memory", "disk"}, sortBy) {
				return nil, invalid
			}
		}
		// A single cold collector sample has no CPU or throughput deltas.
		a.collector.Snapshot()
		time.Sleep(400 * time.Millisecond)
		s := a.collector.Snapshot()
		if args[0] == "status" {
			return reading(s), nil
		}
		list := tasks(s)
		if pid != 0 {
			for _, p := range list {
				if p.PID == pid {
					return p, nil
				}
			}
			return nil, errors.New("process is no longer visible")
		}
		sortTasks(list, sortBy)
		return list[:min(len(list), 25)], nil
	case "history", "at", "events":
		return historyQuery(args)
	case "services":
		scope := "user"
		if len(args) > 2 {
			return nil, invalid
		}
		if len(args) == 2 {
			scope = args[1]
		}
		services, err := a.Services(scope)
		if err != nil {
			return nil, err
		}
		// Service descriptions may include arbitrary application arguments.
		for i := range services {
			services[i].Description = ""
		}
		return services, nil
	case "startup":
		if len(args) == 1 {
			return a.Startup(), nil
		}
	case "storage", "apps", "power", "activity":
		if len(args) != 1 {
			return nil, invalid
		}
		switch args[0] {
		case "storage":
			return capacityReport()
		case "power":
			return a.Power()
		case "activity":
			return a.Activity()
		case "apps":
			report, err := a.Applications()
			return report.summary(), err
		}
	case "drives":
		if len(args) == 1 {
			report, err := a.Disks()
			return driveSummary(report), err
		}
	case "connections":
		if len(args) == 1 {
			list, err := a.Connections()
			return flaggedConnections(list, a.Blocked()), err
		}
	case "check-update":
		if len(args) == 1 {
			return a.CheckUpdate()
		}
	}
	return nil, invalid
}

func historyQuery(args []string) (any, error) {
	var at int64
	var err error
	period, metric := "24h", "cpu"
	if args[0] == "at" && len(args) != 2 || args[0] == "events" && len(args) > 2 || len(args) > 4 {
		return nil, errors.New("invalid history arguments. See ryoku-manager --help")
	}
	if args[0] == "at" || len(args) == 4 {
		at, err = strconv.ParseInt(args[len(args)-1], 10, 64)
		if err != nil || at <= 0 {
			return nil, errors.New("use a positive Unix time in milliseconds")
		}
	}
	if args[0] != "at" {
		if len(args) > 1 {
			period = args[1]
		}
		if len(args) > 2 {
			metric = args[2]
		}
		if historyRanges[period] == 0 || !slices.Contains(historyMetrics, metric) {
			return nil, errors.New("unknown history range or metric")
		}
	}
	path, err := historyPath()
	if err != nil {
		return nil, err
	}
	if _, err := os.Stat(path); errors.Is(err, os.ErrNotExist) {
		return nil, errors.New("no history yet. Open RyoManager to start recording")
	}
	db, err := openHistory(path, false)
	if err != nil {
		return nil, err
	}
	defer db.Close()
	if args[0] == "at" {
		return frameAt(db, at)
	}
	t, err := timeline(db, period, metric, 96, at)
	if err != nil {
		return nil, err
	}
	if args[0] == "events" {
		return t.Events, nil
	}
	return struct {
		Recording bool      `json:"recording"`
		Points    []Reading `json:"points"`
	}{t.Recording, t.Points}, nil
}
