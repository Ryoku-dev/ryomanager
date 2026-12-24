package main

import (
	"context"
	_ "embed"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"runtime/debug"
	"strings"
	"sync"
	"time"

	"github.com/aethctl/ryomanager/i18n"
)

//go:embed VERSION
var version string

func (a *App) Version() string {
	v := strings.TrimSpace(version)
	info, ok := debug.ReadBuildInfo()
	if !ok {
		return v
	}
	var commit string
	modified := false
	for _, setting := range info.Settings {
		switch setting.Key {
		case "vcs.revision":
			commit = setting.Value
		case "vcs.modified":
			modified = setting.Value == "true"
		}
	}
	if len(commit) >= 7 {
		revision := commit[:7]
		if modified {
			revision = i18n.Tf("%s + local changes", revision)
		}
		return fmt.Sprintf("%s (%s)", v, revision)
	}
	return v
}

type PackageStatus struct {
	ID        string `json:"id"`
	Installed bool   `json:"installed"`
	Version   string `json:"version"`
	Latest    string `json:"latest"`
	Channel   string `json:"channel"`
	Update    bool   `json:"update"`
	Packaged  bool   `json:"packaged"`
}

// A package transaction can unlink the running executable before verification.
var packagedBuild = func() bool {
	running, _ := os.Executable()
	return running == "/usr/bin/ryomanager"
}()

func packageStatus(data []byte) (PackageStatus, error) {
	var report struct {
		Schema int
		Apps   []PackageStatus
	}
	if json.Unmarshal(data, &report) != nil || report.Schema != 1 {
		return PackageStatus{}, errors.New(i18n.T("Ryoku returned an unreadable application list"))
	}
	for _, p := range report.Apps {
		if p.ID != "ryomanager" {
			continue
		}
		p.Update = p.Installed && p.Version != "" && p.Latest != "" && p.Version != p.Latest && p.Update
		p.Packaged = packagedBuild
		return p, nil
	}
	return PackageStatus{}, errors.New(i18n.T("RyoManager is missing from the Ryoku application catalogue"))
}

func (a *App) CheckUpdate() (PackageStatus, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 35*time.Second)
	defer cancel()
	data, err := exec.CommandContext(ctx, "ryoku", "apps", "list", "--json").Output()
	if err != nil {
		return PackageStatus{}, fmt.Errorf(i18n.T("could not check the Ryoku repository: %w"), err)
	}
	return packageStatus(data)
}

var updateLock sync.Mutex

func (a *App) Update() (PackageStatus, error) {
	if !updateLock.TryLock() {
		return PackageStatus{}, errors.New(i18n.T("an update is already running"))
	}
	defer updateLock.Unlock()
	return updatePackage(a.CheckUpdate, func() error {
		cmd := exec.Command("/usr/bin/pkexec", "/usr/bin/ryoku-host", "apps", "ryoku", "update", "ryomanager")
		if _, err := cmd.Output(); err != nil {
			if failure, ok := err.(*exec.ExitError); ok {
				if failure.ExitCode() == 126 || failure.ExitCode() == 130 {
					return errors.New(i18n.T("update cancelled"))
				}
				if detail := strings.TrimSpace(string(failure.Stderr)); detail != "" {
					return fmt.Errorf(i18n.T("update failed: %.400s"), detail)
				}
			}
			return fmt.Errorf(i18n.T("could not complete the Ryoku package update: %w"), err)
		}
		return nil
	})
}

func updatePackage(check func() (PackageStatus, error), install func() error) (PackageStatus, error) {
	before, err := check()
	if err != nil {
		return before, err
	}
	if !before.Update {
		return before, errors.New(i18n.T("there is no available package update to install"))
	}
	if err = install(); err != nil {
		return before, err
	}
	after, err := check()
	if err != nil {
		return before, fmt.Errorf(i18n.T("could not verify the installed version: %w"), err)
	}
	reached := after.Version == before.Latest || after.Version == after.Latest
	if !reached || !after.Installed || after.Version == "" || after.Version == before.Version || after.Update {
		return after, errors.New(i18n.T("the installed version did not reach the available version. Check for updates again"))
	}
	return after, nil
}
