package main

import (
	"errors"
	"testing"
)

func TestPackageStatus(t *testing.T) {
	for _, body := range []string{`{}`, `{"schema":2,"apps":[{"id":"ryomanager"}]}`, `{"schema":1,"apps":[{"id":"other"}]}`, "broken"} {
		if _, err := packageStatus([]byte(body)); err == nil {
			t.Errorf("accepted %s", body)
		}
	}
	for _, tc := range []struct {
		fields string
		want   bool
	}{
		{`"installed":true,"version":"1","latest":"2","update":true`, true},
		{`"installed":false,"version":"1","latest":"2","update":true`, false},
		{`"installed":true,"version":"1","latest":"1","update":true`, false},
		{`"installed":true,"version":"1","update":true`, false},
		{`"installed":true,"version":"2","latest":"1","update":false`, false},
	} {
		s, err := packageStatus([]byte(`{"schema":1,"apps":[{"id":"unrelated"},{"id":"ryomanager",` + tc.fields + `}]}`))
		if err != nil || s.Update != tc.want || s.ID != "ryomanager" {
			t.Errorf("%s => %+v %v", tc.fields, s, err)
		}
	}
}

func TestUpdateRechecksAndVerifiesTheInstalledVersion(t *testing.T) {
	available := PackageStatus{Installed: true, Version: "1", Latest: "2", Update: true}
	current := PackageStatus{Installed: true, Version: "2", Latest: "2"}
	cancelled := errors.New("cancelled")
	for _, tc := range []struct {
		name                  string
		before, after         PackageStatus
		installErr, verifyErr error
		calls                 int
		ok                    bool
	}{
		{"success", available, current, nil, nil, 1, true},
		{"no update", current, current, nil, nil, 0, false},
		{"cancel", available, current, cancelled, nil, 1, false},
		{"no change", available, available, nil, nil, 1, false},
		{"wrong package", available, PackageStatus{Installed: true, Version: "0"}, nil, nil, 1, false},
		{"offline", available, current, nil, errors.New("unavailable"), 1, false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			checks, calls := 0, 0
			result, err := updatePackage(func() (PackageStatus, error) {
				checks++
				if checks == 1 {
					return tc.before, nil
				}
				return tc.after, tc.verifyErr
			}, func() error { calls++; return tc.installErr })
			if (err == nil) != tc.ok || calls != tc.calls || tc.ok && result != current || tc.installErr != nil && !errors.Is(err, cancelled) {
				t.Errorf("checks %d calls %d status %+v, err %v", checks, calls, result, err)
			}
		})
	}
}
