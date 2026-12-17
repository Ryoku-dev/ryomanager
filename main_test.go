package main

import (
	"errors"
	"fmt"
	"os/exec"
	"testing"
)

func TestNativeCalls(t *testing.T) {
	blocked := errors.New("wrong identity")
	methods := map[string]any{
		"Check": func(pid int, start uint64) (bool, error) {
			if pid != 2 || start != 3 {
				return false, blocked
			}
			return true, nil
		},
	}
	for _, input := range []string{"[]", "[2]", "[2,null]", "[2,-1]", "[2,2.1]", "[2,3,4]", "[2,\"3\"]"} {
		if _, err := invokeUI(methods, "Check", input); err == nil || errors.Is(err, blocked) {
			t.Errorf("accepted invalid input %s", input)
		}
	}
	if _, err := invokeUI(methods, "Check", "[1,3]"); !errors.Is(err, blocked) {
		t.Fatal(err)
	}
	if data, err := invokeUI(methods, "Check", "[2,3]"); err != nil || string(data) != "true" {
		t.Fatal(string(data), err)
	}
	if _, err := invokeUI(methods, "shutdown", "[]"); err == nil {
		t.Fatal("accepted unlisted method")
	}
}

// The window showed a tool's failure word for word: "could not open Ryoku Settings: exit status 1".
func TestReadableErrors(t *testing.T) {
	exit := exec.Command("false").Run()
	missingRun := exec.Command("ryoku-no-such-program").Run()
	for _, c := range []struct {
		err  error
		want string
	}{
		{fmt.Errorf("the power service could not change the profile: %w", exit), "The power service could not change the profile"},
		{fmt.Errorf("could not open Ryoku Settings: %w", missingRun), "Could not open Ryoku Settings"},
		{errors.New("that process has exited"), "That process has exited"},
		{exit, "That did not work. Try again"},
	} {
		if got := readable(c.err); got != c.want {
			t.Errorf("readable(%q) = %q, want %q", c.err, got, c.want)
		}
	}
}
