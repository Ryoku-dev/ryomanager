package main

import (
	"cmp"
	"context"
	"errors"
	"fmt"
	"os/exec"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/aethctl/ryomanager/i18n"
)

type PowerReport struct {
	Active          string   `json:"active_profile"`
	Profiles        []string `json:"profiles"`
	ChargeLimit     int      `json:"charge_limit"`
	ChargeSupported bool     `json:"charge_limit_supported"`
	ASPM            string   `json:"aspm"`
	ASPMSupported   bool     `json:"aspm_supported"`
	Graphics        string   `json:"graphics"`
}

func profileState() (PowerReport, error) {
	var state PowerReport
	err := readReport(&state, "ryoku-shell", "powerprofiles", "state")
	return state, err
}

func (a *App) Power() (PowerReport, error) {
	state, profileErr := profileState()
	if state.Profiles == nil {
		state.Profiles = []string{}
	}
	var charge PowerReport
	chargeErr := readReport(&charge, "ryoku-power", "status", "--json")
	if chargeErr == nil {
		state.ChargeLimit, state.ChargeSupported = charge.ChargeLimit, charge.ChargeSupported
		state.ASPM, state.ASPMSupported = charge.ASPM, charge.ASPMSupported
	}
	var gpu struct {
		Mode    string
		Applies bool
	}
	if err := readReport(&gpu, "ryoku-hub", "gpu", "mode", "get"); err == nil && gpu.Applies {
		state.Graphics = gpu.Mode
	}
	if profileErr != nil && chargeErr != nil && state.Graphics == "" {
		return state, profileErr
	}
	return state, nil
}

var profileWrite sync.Mutex

func (a *App) SetPowerProfile(expected, profile string) (PowerReport, error) {
	profileWrite.Lock()
	defer profileWrite.Unlock()
	switch profile {
	case "power-saver", "balanced", "performance":
	default:
		return PowerReport{}, errors.New("unknown power profile")
	}
	state, err := profileState()
	if err != nil {
		return state, err
	}
	if state.Active != expected || !slices.Contains(state.Profiles, profile) {
		return state, errors.New(i18n.T("power profiles changed. Refresh before choosing again"))
	}
	if state.Active != profile {
		ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
		defer cancel()
		if err := exec.CommandContext(ctx, "ryoku-shell", "powerprofiles", "set", profile).Run(); err != nil {
			return state, fmt.Errorf(i18n.T("the power service could not change the profile: %w"), err)
		}
	}
	after, err := a.Power()
	if err == nil && after.Active != profile {
		err = errors.New(i18n.T("the power service did not confirm the new profile. Refresh to check its state"))
	}
	return after, err
}

func (a *App) SetChargeLimit(percent int) (PowerReport, error) {
	if percent < 50 || percent > 100 {
		return PowerReport{}, errors.New(i18n.T("choose a limit from 50 to 100 percent"))
	}
	ctx, cancel := context.WithTimeout(context.Background(), time.Minute)
	defer cancel()
	if out, err := exec.CommandContext(ctx, "ryoku-power", "charge-limit", "set", strconv.Itoa(percent)).CombinedOutput(); err != nil {
		return PowerReport{}, fmt.Errorf(i18n.T("the charge limit did not change: %.300s"), cmp.Or(strings.TrimSpace(string(out)), err.Error()))
	}
	return a.Power()
}
