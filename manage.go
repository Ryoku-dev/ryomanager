package main

import (
	"errors"
	"strconv"
	"strings"
)

const changeUsage = `
Changes. Each one checks its target again and reports what it did.

  ryoku-manager end-process <pid> [force]
                                     Ask a process to exit, or stop it at once
  ryoku-manager suspend-process <pid>
  ryoku-manager resume-process <pid>
  ryoku-manager set-priority <pid> <nice>
                                     -20 (first) to 19 (last). Raising needs root
  ryoku-manager service <start|stop|restart> <unit>
                                     One of your loaded user services
  ryoku-manager set-profile <power-saver|balanced|performance>
  ryoku-manager charge-limit <percent>
                                     Stop charging at 50 to 100 percent
  ryoku-manager startup-entry <on|off> <file>
                                     An entry from startup that has a file
  ryoku-manager app <install|update|remove> <key>
                                     A key from apps. Asks for a password
  ryoku-manager mount|unmount|eject <device>
                                     A device from drives, such as sda1 or sda
  ryoku-manager block-address <ip>   Drop all traffic with an address until restart
  ryoku-manager unblock-address <ip>

Creating, resizing, formatting and deleting volumes is only possible in the
desktop app, where the drive is drawn and the change is confirmed by name.
`

type done struct {
	Done string `json:"done"`
}

// change runs the verbs that write. ok is false when the verb is not one of them.
func change(a *App, args []string) (result any, ok bool, err error) {
	invalid := errors.New("invalid arguments. See ryoku-manager --help")
	verb, rest := args[0], args[1:]
	say := func(text string, err error) (any, bool, error) {
		if err != nil {
			return nil, true, err
		}
		return done{text}, true, nil
	}
	process := func(want int) (int, uint64, error) {
		if len(rest) != want {
			return 0, 0, invalid
		}
		pid, err := strconv.Atoi(rest[0])
		if err != nil || pid < 2 {
			return 0, 0, invalid
		}
		start, alive := processStartTime(pid)
		if !alive {
			return 0, 0, errors.New("that process has exited")
		}
		return pid, start, nil
	}
	switch verb {
	case "end-process":
		force := len(rest) == 2 && rest[1] == "force"
		if len(rest) == 2 && !force {
			return nil, true, invalid
		}
		pid, start, err := process(len(rest))
		if err != nil {
			return nil, true, err
		}
		return say("asked process "+rest[0]+" to exit", a.EndProcess(pid, start, force))
	case "suspend-process", "resume-process":
		pid, start, err := process(1)
		if err != nil {
			return nil, true, err
		}
		action := strings.TrimSuffix(verb, "-process")
		return say(map[string]string{"suspend": "suspended", "resume": "resumed"}[action]+" process "+rest[0], a.SignalProcess(pid, start, action))
	case "set-priority":
		pid, start, err := process(2)
		if err != nil {
			return nil, true, err
		}
		nice, err := strconv.Atoi(rest[1])
		if err != nil || nice < -20 || nice > 19 {
			return nil, true, invalid
		}
		return say("set the priority of process "+rest[0]+" to "+rest[1], a.SetPriority(pid, start, nice))
	case "service":
		if len(rest) != 2 {
			return nil, true, invalid
		}
		return say(rest[0]+" "+rest[1], a.ManageService(rest[1], rest[0]))
	case "set-profile":
		if len(rest) != 1 {
			return nil, true, invalid
		}
		state, err := profileState()
		if err != nil {
			return nil, true, err
		}
		report, err := a.SetPowerProfile(state.Active, rest[0])
		return report, true, err
	case "charge-limit":
		if len(rest) != 1 {
			return nil, true, invalid
		}
		percent, err := strconv.Atoi(rest[0])
		if err != nil {
			return nil, true, invalid
		}
		report, err := a.SetChargeLimit(percent)
		return report, true, err
	case "startup-entry":
		if len(rest) != 2 || rest[0] != "on" && rest[0] != "off" {
			return nil, true, invalid
		}
		return say("turned "+rest[1]+" "+rest[0], a.SetAutostart(rest[1], rest[0] == "on"))
	case "app":
		if len(rest) != 2 {
			return nil, true, invalid
		}
		if _, err := a.Applications(); err != nil {
			return nil, true, err
		}
		return say(rest[0]+" "+rest[1], a.ChangeApp(rest[1], rest[0]))
	case "mount", "unmount", "eject":
		if len(rest) != 1 {
			return nil, true, invalid
		}
		target, err := a.diskTarget(verb, rest[0])
		if err != nil {
			return nil, true, err
		}
		return say(verb+" "+rest[0], a.ChangeDisk(target))
	case "block-address", "unblock-address":
		if len(rest) != 1 {
			return nil, true, invalid
		}
		write := a.BlockAddress
		if verb == "unblock-address" {
			write = a.UnblockAddress
		}
		list, err := write(rest[0])
		return struct {
			Blocked []string `json:"blocked"`
		}{list}, true, err
	}
	return nil, false, nil
}

func (a *App) diskTarget(verb, device string) (DiskChange, error) {
	report, err := a.Disks()
	if err != nil {
		return DiskChange{}, err
	}
	device = strings.TrimPrefix(device, "/dev/")
	for _, d := range report.Disks {
		if verb == "eject" {
			if d.Device == device {
				return DiskChange{Action: verb, Disk: d.ID}, nil
			}
			continue
		}
		for _, r := range d.Regions {
			if r.ID != "" && r.Device == device {
				return DiskChange{Action: verb, Disk: d.ID, ID: r.ID, UUID: r.UUID, Offset: r.Offset, Size: r.Size}, nil
			}
		}
	}
	return DiskChange{}, errors.New("no such device. See ryoku-manager drives")
}

// driveSummary leaves out mount paths, which can name people and projects.
func driveSummary(report DiskReport) any {
	type volume struct {
		Device    string `json:"device,omitempty"`
		Kind      string `json:"kind"`
		Name      string `json:"name,omitempty"`
		Letter    string `json:"letter,omitempty"`
		FS        string `json:"fs,omitempty"`
		Size      uint64 `json:"size"`
		Available uint64 `json:"available,omitempty"`
		Mounted   bool   `json:"mounted"`
		System    bool   `json:"system"`
	}
	type drive struct {
		Device    string   `json:"device"`
		Name      string   `json:"name"`
		Bus       string   `json:"bus"`
		Size      uint64   `json:"size"`
		Health    string   `json:"health,omitempty"`
		Removable bool     `json:"removable"`
		Volumes   []volume `json:"volumes"`
	}
	out := []drive{}
	for _, d := range report.Disks {
		entry := drive{d.Device, d.Name, d.Bus, d.Size, d.Health, d.Removable, []volume{}}
		for _, r := range d.Regions {
			entry.Volumes = append(entry.Volumes, volume{r.Device, r.Kind, r.Label, r.Letter, r.FS, r.Size, r.Available, len(r.Mounts) > 0, r.System})
		}
		out = append(out, entry)
	}
	return out
}

// flaggedConnections lists what the checks found, not everything the person is
// connected to.
func flaggedConnections(list []Connection, blocked []string) any {
	out := []Connection{}
	for _, c := range list {
		if len(c.Findings) > 0 {
			out = append(out, c)
		}
	}
	return struct {
		Total   int          `json:"total"`
		Flagged []Connection `json:"flagged"`
		Blocked []string     `json:"blocked"`
	}{len(list), out, blocked}
}
