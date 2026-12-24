package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os/exec"
	"slices"
	"strings"
	"time"

	"github.com/aethctl/ryomanager/i18n"
)

type Service struct {
	Unit        string `json:"unit"`
	Description string `json:"description"`
	Active      string `json:"active"`
	Sub         string `json:"sub"`
}

func systemctl(scope string, args ...string) ([]byte, error) {
	if scope != "user" && scope != "system" {
		return nil, errors.New(i18n.T("choose user or system services"))
	}
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	data, err := exec.CommandContext(ctx, "systemctl", append([]string{"--" + scope, "--no-pager", "--no-ask-password"}, args...)...).Output()
	if failure, ok := err.(*exec.ExitError); ok {
		return nil, fmt.Errorf("service manager: %.300s", strings.TrimSpace(string(failure.Stderr)))
	}
	return data, err
}

func (a *App) Services(scope string) ([]Service, error) {
	data, err := systemctl(scope, "list-units", "--all", "--type=service", "--output=json")
	if err != nil {
		return nil, err
	}
	services := []Service{}
	if err = json.Unmarshal(data, &services); err != nil {
		return nil, err
	}
	return services, nil
}

func (a *App) ManageService(unit, action string) error {
	if !slices.Contains([]string{"start", "stop", "restart"}, action) || !strings.HasSuffix(unit, ".service") || strings.ContainsAny(unit, "*?[]/") {
		return errors.New("invalid user service or action")
	}
	services, err := a.Services("user")
	if err != nil {
		return err
	}
	if !slices.ContainsFunc(services, func(s Service) bool { return s.Unit == unit }) {
		return errors.New(i18n.T("this user service is no longer loaded"))
	}
	_, err = systemctl("user", action, "--", unit)
	return err
}
