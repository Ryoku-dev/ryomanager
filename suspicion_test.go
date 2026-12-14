package main

import (
	"os/exec"
	"strings"
	"testing"
)

func TestSuspicion(t *testing.T) {
	web := Connection{Protocol: "TCP", Local: "192.168.1.5:40000", Remote: "203.0.113.9:443", State: "Established"}
	odd := web
	odd.Remote = "203.0.113.9:4444"
	open := Connection{Protocol: "TCP", Local: "0.0.0.0:8080", Remote: "0.0.0.0:0", State: "Listening"}
	local := Connection{Protocol: "TCP", Local: "127.0.0.1:40000", Remote: "127.0.0.1:4444", State: "Established"}
	for _, c := range []struct {
		name string
		conn Connection
		prog program
		want string
	}{
		{"browser", web, program{exe: "/usr/lib/firefox/firefox"}, ""},
		{"updated while running", web, program{exe: "/usr/bin/app (deleted)"}, ""},
		{"own build", web, program{exe: "/home/me/project/app"}, ""},
		{"appimage", web, program{exe: "/tmp/.mount_App1/app"}, ""},
		{"shell over ssh", web, program{exe: "/usr/bin/bash", name: "bash"}, ""},
		{"temporary", web, program{exe: "/tmp/x"}, "alert"},
		{"deleted itself", web, program{exe: "/dev/shm/x (deleted)"}, "alert"},
		{"in memory", web, program{exe: "/memfd:a (deleted)"}, "alert"},
		{"reverse shell", web, program{exe: "/usr/bin/bash", wired: true}, "alert"},
		{"reverse python", web, program{exe: "/usr/bin/python3.14", wired: true}, "alert"},
		{"fake kernel thread", web, program{exe: "/home/me/a", args: []string{"[kworker/0:1]"}}, "alert"},
		{"script from tmp", web, program{exe: "/usr/bin/python3", args: []string{"python3", "/tmp/a.py"}}, "alert"},
		{"preloaded", web, program{exe: "/usr/bin/curl", preload: "/tmp/a.so"}, "alert"},
		{"open to change", web, program{exe: "/home/me/a", writable: true}, "alert"},
		{"packaged on an odd port", odd, program{exe: "/usr/bin/irssi"}, "notice"},
		{"unknown on an odd port", odd, program{exe: "/home/me/a"}, "alert"},
		{"own server", open, program{exe: "/home/me/a"}, "notice"},
		{"packaged server", open, program{exe: "/usr/bin/sshd"}, ""},
		{"loopback stays quiet", local, program{exe: "/tmp/x", wired: true}, ""},
	} {
		c.conn.Reach = reach(c.conn)
		got := ""
		for _, f := range suspicion(c.conn, c.prog) {
			if got != "alert" {
				got = f.Level
			}
		}
		if got != c.want {
			t.Errorf("%s: got %q, want %q", c.name, got, c.want)
		}
	}
}

func TestReach(t *testing.T) {
	for remote, want := range map[string]string{
		"127.0.0.1:80": "this computer", "[::1]:80": "this computer", "192.168.1.1:53": "local network",
		"100.77.59.6:443": "local network", "[fe80::1]:80": "local network", "203.0.113.9:443": "internet", "[2001:db8::1]:443": "internet",
	} {
		if got := reach(Connection{Local: "192.168.1.5:1", Remote: remote, State: "Established"}); got != want {
			t.Errorf("%s: %s", remote, got)
		}
	}
}

func TestBlockRules(t *testing.T) {
	for _, address := range []string{"127.0.0.1", "0.0.0.0", "::1", "224.0.0.1", "fe80::1", "1.2.3.4; flush ruleset", "host"} {
		if _, err := blockable(address); err == nil {
			t.Errorf("accepted %q", address)
		}
	}
	ip, err := blockable("::ffff:203.0.113.9")
	if err != nil || !strings.HasSuffix(blockRules(ip), "blocked4 { 203.0.113.9 }\n") {
		t.Fatal(ip, err)
	}
	// A private network namespace checks the rules in the real kernel.
	script := "nft -f - && ! ping -c1 -W1 203.0.113.9 && nft list set inet ryomanager blocked4"
	cmd := exec.Command("unshare", "--user", "--map-root-user", "--net", "sh", "-c", script)
	cmd.Stdin = strings.NewReader(strings.Repeat(blockRules(ip), 2))
	out, err := cmd.CombinedOutput()
	if err != nil && (strings.Contains(string(out), "not permitted") || strings.Contains(string(out), "not found")) {
		t.Skip("no private network namespace here")
	}
	if err != nil || !strings.Contains(string(out), "203.0.113.9") {
		t.Fatalf("%v\n%s", err, out)
	}
}

func TestReadRegistry(t *testing.T) {
	got, err := readRegistry([]byte(`{"name":"EXAMPLE-NET","country":"NL","entities":[{"roles":["registrant"],
"vcardArray":["vcard",[["version",{},"text","4.0"],["fn",{},"text","Example Org"]]],
"entities":[{"roles":["abuse"],"vcardArray":["vcard",[["email",{},"text","abuse@example.org"]]]}]}]}`))
	if err != nil || got.Owner != "Example Org" || got.Contact != "abuse@example.org" || got.Network != "EXAMPLE-NET" {
		t.Fatalf("%+v %v", got, err)
	}
	if _, err := readRegistry([]byte("<html>")); err == nil {
		t.Fatal("accepted a web page")
	}
}
