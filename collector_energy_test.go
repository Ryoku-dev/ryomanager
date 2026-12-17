package main

import (
	"os"
	"path/filepath"
	"testing"
)

// A laptop with a battery said "On battery" while plugged in: the charger's own supply was never read.
func TestEnergySourceFollowsTheCharger(t *testing.T) {
	for _, c := range []struct {
		name, supply, kind, online, want string
	}{
		{"mains plugged in", "ADP0", "Mains", "1", "ac"},
		{"mains unplugged", "ADP0", "Mains", "0", "battery"},
		{"usb-c charger", "ucsi-source-psy-USBC000:001", "USB", "1", "ac"},
	} {
		t.Run(c.name, func(t *testing.T) {
			root := t.TempDir()
			write := func(dir, name, value string) {
				t.Helper()
				if err := os.MkdirAll(filepath.Join(root, dir), 0o755); err != nil {
					t.Fatal(err)
				}
				if err := os.WriteFile(filepath.Join(root, dir, name), []byte(value+"\n"), 0o644); err != nil {
					t.Fatal(err)
				}
			}
			write("BAT0", "type", "Battery")
			write("BAT0", "capacity", "93")
			write("BAT0", "status", "Not charging")
			write(c.supply, "type", c.kind)
			write(c.supply, "online", c.online)
			if got := readEnergyIn(root).Source; got != c.want {
				t.Fatalf("source = %q, want %q", got, c.want)
			}
		})
	}
}
