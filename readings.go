package main

import (
	"cmp"
	"math"
	"slices"
)

// Shared by history and the desktop agent. Keep the data projection explicit:
// process arguments, windows, paths, account names and network addresses stay local.
type Reading struct {
	Time        int64    `json:"time"`
	CPU         float64  `json:"cpu"`
	Memory      float64  `json:"memory"`
	Disk        float64  `json:"disk"`
	Network     float64  `json:"network"`
	GPU         *float64 `json:"gpu"`
	Temperature *float64 `json:"temperature"`
	Battery     *float64 `json:"battery"`
	Processes   int      `json:"processes"`
}

type TaskReading struct {
	PID     int      `json:"pid"`
	Name    string   `json:"name"`
	CPU     float64  `json:"cpu"`
	Memory  uint64   `json:"memory"`
	Disk    *float64 `json:"disk"`
	Threads uint64   `json:"threads"`
}

func reading(s Snapshot) Reading {
	r := Reading{Time: s.TimestampMS, CPU: s.CPU.Usage, Processes: s.ProcessCount, Battery: s.Energy.BatteryPercent}
	if s.Memory.Total > 0 {
		r.Memory = 100 * float64(s.Memory.Used) / float64(s.Memory.Total)
	}
	for _, d := range s.Disks {
		r.Disk += d.ReadRate + d.WriteRate
	}
	for _, n := range s.Networks {
		if n.Kind != "loopback" && n.Kind != "virtual" {
			r.Network += n.RxRate + n.TxRate
		}
	}
	for _, g := range s.GPUs {
		if g.Usage != nil && (r.GPU == nil || *g.Usage > *r.GPU) {
			r.GPU = g.Usage
		}
	}
	if s.Thermal.Hotspot != nil {
		r.Temperature = &s.Thermal.Hotspot.Temperature
	}
	return r
}

func tasks(s Snapshot) []TaskReading {
	list := make([]TaskReading, 0, s.ProcessCount)
	for _, group := range s.Groups {
		for _, p := range group.Members {
			t := TaskReading{PID: p.PID, Name: p.Name, CPU: math.Round(p.CPU*10) / 10, Memory: p.Memory, Threads: p.Threads}
			if p.DiskRead != nil && p.DiskWrite != nil {
				disk := math.Round(*p.DiskRead + *p.DiskWrite)
				t.Disk = &disk
			}
			list = append(list, t)
		}
	}
	return list
}

func sortTasks(list []TaskReading, metric string) {
	slices.SortFunc(list, func(a, b TaskReading) int {
		switch metric {
		case "memory":
			return cmp.Or(cmp.Compare(b.Memory, a.Memory), cmp.Compare(a.PID, b.PID))
		case "disk":
			if a.Disk == nil && b.Disk != nil {
				return 1
			}
			if a.Disk != nil && b.Disk == nil {
				return -1
			}
			if a.Disk != nil && b.Disk != nil && *a.Disk != *b.Disk {
				return cmp.Compare(*b.Disk, *a.Disk)
			}
		}
		return cmp.Or(cmp.Compare(b.CPU, a.CPU), cmp.Compare(b.Memory, a.Memory), cmp.Compare(a.PID, b.PID))
	})
}

func leaders(s Snapshot) []TaskReading {
	list := tasks(s)
	top := make([]TaskReading, 0, 15)
	seen := map[int]bool{}
	for _, key := range []string{"cpu", "memory", "disk"} {
		sortTasks(list, key)
		for _, t := range list[:min(5, len(list))] {
			if !seen[t.PID] && (key != "disk" || t.Disk != nil && *t.Disk > 0) {
				seen[t.PID] = true
				top = append(top, t)
			}
		}
	}
	return top
}
