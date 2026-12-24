package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os/exec"
	"time"

	"github.com/aethctl/ryomanager/i18n"
)

func readReport(dest any, program string, args ...string) error {
	return readReportFor(10*time.Second, dest, program, args...)
}

func readReportFor(limit time.Duration, dest any, program string, args ...string) error {
	ctx, cancel := context.WithTimeout(context.Background(), limit)
	defer cancel()
	out, err := exec.CommandContext(ctx, program, args...).Output()
	if ctx.Err() != nil {
		return fmt.Errorf(i18n.T("%s took too long to respond"), program)
	}
	if err != nil {
		return fmt.Errorf(i18n.T("%s is unavailable: %w"), program, err)
	}
	if err := json.Unmarshal(out, dest); err != nil {
		return fmt.Errorf(i18n.T("could not read the report from %s: %w"), program, err)
	}
	return nil
}

func (a *App) OpenSettings(page string) error {
	switch page {
	case "updates", "graphics", "power", "performance", "users", "ryoku-apps":
	default:
		return errors.New("unknown settings page")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	defer cancel()
	if err := exec.CommandContext(ctx, "ryoku-shell", "hub", "open", page).Run(); err != nil {
		return fmt.Errorf(i18n.T("could not open Ryoku Settings: %w"), err)
	}
	return nil
}

type DayUsage struct {
	Date  string  `json:"date"`
	Hours float64 `json:"hours"`
}

type ActivityReport struct {
	Source string     `json:"source"`
	Since  string     `json:"since"`
	Boots  int        `json:"boots"`
	Days   []DayUsage `json:"days"`
}

func (a *App) Activity() (ActivityReport, error) {
	var report ActivityReport
	err := readReport(&report, "ryoku-hub", "activity", "14")
	if report.Days == nil {
		report.Days = []DayUsage{}
	}
	return report, err
}
