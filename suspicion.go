package main

import (
	"net/netip"
	"os"
	"path/filepath"
	"slices"
	"strconv"
	"strings"

	"github.com/aethctl/ryomanager/i18n"
)

// Finding is one reason a connection stands out. An alert is something honest
// programs do not do; a notice is only worth a look.
type Finding struct {
	Level string `json:"level"`
	Text  string `json:"text"`
}

// program is what the checks read about the process behind a socket.
type program struct {
	name     string
	exe      string
	args     []string
	preload  string
	writable bool
	// The socket is the program's own keyboard and screen.
	wired bool
}

var shells = []string{"sh", "bash", "dash", "zsh", "fish", "ksh", "busybox", "nc", "ncat", "netcat", "socat"}
var interpreters = []string{"python", "perl", "ruby", "php", "lua", "node"}

// Ports that miners and remote-control kits use by default and little else does.
var watchedPorts = map[uint16]string{
	1337: "remote-control kits", 4444: "remote-control kits", 5554: "remote-control kits", 6666: "remote-control kits",
	6667: "chat bots that take orders", 31337: "remote-control kits", 3333: "coin miners", 5555: "coin miners",
	7777: "coin miners", 14433: "coin miners", 14444: "coin miners", 45560: "coin miners", 45700: "coin miners",
}

// One whole sentence for each kind of watched port, so it can be translated.
var portUse = map[string]func(uint16) string{
	"remote-control kits": func(p uint16) string { return i18n.Tf("Port %d is commonly used by remote-control kits.", p) },
	"chat bots that take orders": func(p uint16) string {
		return i18n.Tf("Port %d is commonly used by chat bots that take orders.", p)
	},
	"coin miners": func(p uint16) string { return i18n.Tf("Port %d is commonly used by coin miners.", p) },
}

func temporary(path string) bool {
	// An AppImage runs from a private mount under /tmp, and go run builds there.
	if strings.HasPrefix(path, "/tmp/.mount_") || strings.HasPrefix(path, "/tmp/go-build") {
		return false
	}
	for _, dir := range []string{"/tmp/", "/var/tmp/", "/dev/shm/", "/run/shm/"} {
		if strings.HasPrefix(path, dir) {
			return true
		}
	}
	return false
}

func packaged(path string) bool {
	for _, dir := range []string{"/usr/", "/opt/", "/nix/store/", "/app/", "/var/lib/flatpak/", "/snap/", "/lib/", "/bin/"} {
		if strings.HasPrefix(path, dir) {
			return !strings.HasPrefix(path, "/usr/local/")
		}
	}
	return false
}

func anyOf(name string, list []string) bool {
	name = strings.TrimRight(filepath.Base(name), "0123456789.")
	return slices.Contains(list, name)
}

// reach says how far a connection goes.
func reach(c Connection) string {
	host := func(s string) netip.Addr {
		ap, _ := netip.ParseAddrPort(s)
		return ap.Addr().Unmap()
	}
	if c.State == "Listening" || c.State == "Bound" {
		if host(c.Local).IsLoopback() {
			return "this computer"
		}
		return "open"
	}
	switch remote := host(c.Remote); {
	case remote.IsLoopback() || remote.IsUnspecified():
		return "this computer"
	case remote.IsPrivate() || remote.IsLinkLocalUnicast() || remote.IsMulticast() || sharedRange.Contains(remote):
		return "local network"
	}
	return "internet"
}

// Carrier and VPN addresses, such as Tailscale's.
var sharedRange = netip.MustParsePrefix("100.64.0.0/10")

func suspicion(c Connection, p program) []Finding {
	out := []Finding{}
	alert := func(text string) { out = append(out, Finding{"alert", text}) }
	notice := func(text string) { out = append(out, Finding{"notice", text}) }
	if c.Reach == "this computer" {
		return out
	}
	exe := strings.TrimSuffix(p.exe, " (deleted)")
	removed := exe != p.exe
	shell := anyOf(exe, shells)
	switch {
	case strings.HasPrefix(exe, "/memfd:"):
		alert(i18n.T("The program runs from memory and has no file on disk, so nothing is left to inspect."))
	case temporary(exe) && removed:
		alert(i18n.T("The program started from a temporary folder and then deleted itself."))
	case temporary(exe):
		alert(i18n.T("The program runs from a temporary folder, where installed software never lives."))
	}
	if p.wired && (shell || anyOf(exe, interpreters)) && c.Reach != "open" {
		alert(i18n.T("A command shell takes its input straight from this connection. That is how someone controls a computer remotely."))
	}
	if strings.HasPrefix(p.name, "[") || len(p.args) > 0 && strings.HasPrefix(p.args[0], "[") && strings.HasSuffix(p.args[0], "]") {
		alert(i18n.T("The program disguises itself as part of the kernel."))
	}
	if temporary(p.preload) {
		alert(i18n.T("Extra code from a temporary folder is loaded into this program."))
	}
	if (shell || anyOf(exe, interpreters)) && len(p.args) > 1 && temporary(p.args[1]) {
		alert(i18n.Tf("It runs a script from a temporary folder: %s", p.args[1]))
	}
	if p.writable {
		alert(i18n.T("Any account on this computer can replace this program's file."))
	}
	if remote, err := netip.ParseAddrPort(c.Remote); err == nil && c.Reach == "internet" {
		if who := watchedPorts[remote.Port()]; who != "" {
			text := portUse[who](remote.Port())
			if packaged(exe) {
				notice(text)
			} else {
				alert(text + " " + i18n.T("The program was not installed by a package manager."))
			}
		}
	}
	if c.Reach == "open" && exe != "" && !packaged(exe) && c.State == "Listening" {
		notice(i18n.T("Other devices can reach this port, and the program was not installed by a package manager."))
	}
	return out
}

func readProgram(pid int, socket string) program {
	root := filepath.Join("/proc", strconv.Itoa(pid))
	link := func(name string) string {
		target, _ := os.Readlink(filepath.Join(root, name))
		return target
	}
	p := program{name: readString(filepath.Join(root, "comm")), exe: link("exe")}
	cmdline, _ := os.ReadFile(filepath.Join(root, "cmdline"))
	if text := strings.TrimRight(string(cmdline), "\x00"); text != "" {
		p.args = strings.Split(text, "\x00")
	}
	p.wired = socket != "" && link("fd/0") == socket && link("fd/1") == socket
	environ, _ := os.ReadFile(filepath.Join(root, "environ"))
	for entry := range strings.SplitSeq(string(environ), "\x00") {
		if value, ok := strings.CutPrefix(entry, "LD_PRELOAD="); ok {
			p.preload = value
		}
	}
	if info, err := os.Stat(p.exe); err == nil && info.Mode().IsRegular() {
		p.writable = info.Mode().Perm()&0o002 != 0
	}
	return p
}
