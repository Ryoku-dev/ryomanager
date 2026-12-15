package main

import (
	"errors"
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
