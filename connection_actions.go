package main

import (
	"cmp"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/netip"
	"os"
	"os/exec"
	"os/user"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"syscall"
	"time"

	"github.com/aethctl/ryomanager/i18n"
)

// asRoot runs one fixed system tool behind the usual password prompt.
func asRoot(stdin string, tool string, args ...string) (string, error) {
	path, err := exec.LookPath(tool)
	if err != nil {
		return "", fmt.Errorf(i18n.T("%s is not installed"), tool)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
	defer cancel()
	cmd := exec.CommandContext(ctx, "/usr/bin/pkexec", append([]string{path}, args...)...)
	cmd.Stdin = strings.NewReader(stdin)
	out, err := cmd.Output()
	if failure, ok := err.(*exec.ExitError); ok {
		if code := failure.ExitCode(); code == 126 || code == 127 {
			return "", errors.New(i18n.T("the password prompt was closed or refused, so nothing changed"))
		}
		return "", fmt.Errorf("%s: %.300s", tool, strings.TrimSpace(string(failure.Stderr)))
	}
	return string(out), err
}

// CutConnection closes one TCP connection and leaves the program running.
func (a *App) CutConnection(protocol, local, remote string) error {
	from, err1 := netip.ParseAddrPort(local)
	to, err2 := netip.ParseAddrPort(remote)
	if err1 != nil || err2 != nil || !strings.HasPrefix(protocol, "TCP") || to.Port() == 0 {
		return errors.New(i18n.T("only an open TCP connection can be cut"))
	}
	out, err := asRoot("", "ss", "-K", "-H", "-n", "-t", "src", from.String(), "dst", to.String())
	if err != nil {
		return err
	}
	if strings.TrimSpace(out) == "" {
		return errors.New(i18n.T("that connection had already closed"))
	}
	return nil
}

// blockable refuses the addresses that would take the computer off its own network.
func blockable(address string) (netip.Addr, error) {
	ip, err := netip.ParseAddr(address)
	if err != nil {
		return ip, errors.New(i18n.T("that is not an IP address"))
	}
	ip = ip.Unmap().WithZone("")
	if ip.IsLoopback() || ip.IsUnspecified() || ip.IsMulticast() || ip.IsLinkLocalUnicast() || ip == netip.MustParseAddr("255.255.255.255") {
		return ip, errors.New(i18n.T("this computer needs that address to work"))
	}
	return ip, nil
}

func blockSet(ip netip.Addr) string {
	if ip.Is4() {
		return "blocked4"
	}
	return "blocked6"
}

// Every line can be repeated without changing the result.
func blockRules(ip netip.Addr) string {
	return `add table inet ryomanager
add set inet ryomanager blocked4 { type ipv4_addr; }
add set inet ryomanager blocked6 { type ipv6_addr; }
add chain inet ryomanager outgoing { type filter hook output priority -10; policy accept; }
add chain inet ryomanager incoming { type filter hook input priority -10; policy accept; }
flush chain inet ryomanager outgoing
flush chain inet ryomanager incoming
add rule inet ryomanager outgoing ip daddr @blocked4 reject
add rule inet ryomanager outgoing ip6 daddr @blocked6 reject
add rule inet ryomanager incoming ip saddr @blocked4 drop
add rule inet ryomanager incoming ip6 saddr @blocked6 drop
add element inet ryomanager ` + blockSet(ip) + " { " + ip.String() + " }\n"
}

type blockList struct {
	Boot      string   `json:"boot"`
	Addresses []string `json:"addresses"`
}

func blockFile() (string, error) {
	path, err := historyPath()
	return filepath.Join(filepath.Dir(path), "blocked.json"), err
}

// Blocked lists what this app blocked since the computer started. The kernel
// forgets the rules on restart, so the list does too.
func (a *App) Blocked() []string {
	path, err := blockFile()
	if err != nil {
		return []string{}
	}
	data, _ := os.ReadFile(path)
	var list blockList
	if json.Unmarshal(data, &list) != nil || list.Boot != readString("/proc/sys/kernel/random/boot_id") || list.Addresses == nil {
		return []string{}
	}
	return list.Addresses
}

func saveBlocked(addresses []string) error {
	path, err := blockFile()
	if err != nil {
		return err
	}
	data, err := json.Marshal(blockList{readString("/proc/sys/kernel/random/boot_id"), addresses})
	if err != nil {
		return err
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return err
	}
	return os.WriteFile(path, data, 0o600)
}

func (a *App) BlockAddress(address string) ([]string, error) {
	list := a.Blocked()
	ip, err := blockable(address)
	if err != nil {
		return list, err
	}
	if _, err := asRoot(blockRules(ip), "nft", "-f", "-"); err != nil {
		return list, err
	}
	if !slices.Contains(list, ip.String()) {
		list = append(list, ip.String())
	}
	return list, saveBlocked(list)
}

func (a *App) UnblockAddress(address string) ([]string, error) {
	list := a.Blocked()
	ip, err := blockable(address)
	if err != nil {
		return list, err
	}
	if !slices.Contains(list, ip.String()) {
		return list, errors.New(i18n.T("that address is not blocked"))
	}
	if _, err := asRoot("", "nft", "delete", "element", "inet", "ryomanager", blockSet(ip), "{", ip.String(), "}"); err != nil {
		return list, err
	}
	list = slices.DeleteFunc(list, func(s string) bool { return s == ip.String() })
	return list, saveBlocked(list)
}

type ConnectionDetail struct {
	Exe     string   `json:"exe"`
	Command string   `json:"command"`
	Package string   `json:"package"`
	User    string   `json:"user"`
	Parents []string `json:"parents"`
	Started int64    `json:"started"`
	Changed int64    `json:"changed"`
}

// ConnectionProgram explains where the program behind a connection came from.
// Nothing leaves the computer for this.
func (a *App) ConnectionProgram(pid int, start uint64) (ConnectionDetail, error) {
	if actual, ok := processStartTime(pid); !ok || actual != start {
		return ConnectionDetail{}, errors.New(i18n.T("that process has exited"))
	}
	p := readProgram(pid, "")
	d := ConnectionDetail{Exe: p.exe, Command: strings.Join(p.args, " "), Parents: []string{}}
	root := filepath.Join("/proc", strconv.Itoa(pid))
	if info, err := os.Stat(root); err == nil {
		d.Started = info.ModTime().UnixMilli()
		if u, err := user.LookupId(strconv.Itoa(fileOwner(info))); err == nil {
			d.User = u.Username
		}
	}
	if info, err := os.Stat(p.exe); err == nil {
		d.Changed = info.ModTime().UnixMilli()
		d.Package = packageOwner(p.exe)
	}
	for at := parentOf(pid); at > 0 && len(d.Parents) < 6; at = parentOf(at) {
		d.Parents = append(d.Parents, readString(filepath.Join("/proc", strconv.Itoa(at), "comm")))
	}
	return d, nil
}

func fileOwner(info os.FileInfo) int {
	if meta, ok := info.Sys().(*syscall.Stat_t); ok {
		return int(meta.Uid)
	}
	return -1
}

func parentOf(pid int) int {
	status, _ := os.ReadFile(filepath.Join("/proc", strconv.Itoa(pid), "status"))
	for line := range strings.Lines(string(status)) {
		if value, ok := strings.CutPrefix(line, "PPid:"); ok {
			parent, _ := strconv.Atoi(strings.TrimSpace(value))
			return parent
		}
	}
	return 0
}

func packageOwner(path string) string {
	ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	defer cancel()
	for _, query := range [][]string{{"pacman", "-Qqo", "--", path}, {"rpm", "-qf", "--", path}, {"xbps-query", "-o", path}} {
		if _, err := exec.LookPath(query[0]); err != nil {
			continue
		}
		if out, err := exec.CommandContext(ctx, query[0], query[1:]...).Output(); err == nil {
			name, _, _ := strings.Cut(strings.TrimSpace(string(out)), "\n")
			return name
		}
	}
	return ""
}

type AddressDetail struct {
	Names   []string `json:"names"`
	Network string   `json:"network"`
	Owner   string   `json:"owner"`
	Country string   `json:"country"`
	Contact string   `json:"contact"`
}

// LookUpAddress asks the public address registry who runs an address. It sends
// that address and nothing else, and only when the person asks for it.
func (a *App) LookUpAddress(address string) (AddressDetail, error) {
	ip, err := blockable(address)
	if err != nil {
		return AddressDetail{}, err
	}
	if ip.IsPrivate() || sharedRange.Contains(ip) {
		return AddressDetail{}, errors.New(i18n.T("this address belongs to your own network, so no registry lists it"))
	}
	ctx, cancel := context.WithTimeout(context.Background(), 12*time.Second)
	defer cancel()
	names, _ := net.DefaultResolver.LookupAddr(ctx, ip.String())
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, "https://rdap.org/ip/"+ip.String(), nil)
	if err != nil {
		return AddressDetail{}, err
	}
	request.Header.Set("Accept", "application/rdap+json")
	request.Header.Set("User-Agent", "address-lookup")
	reply, err := http.DefaultClient.Do(request)
	if err != nil {
		return AddressDetail{Names: names}, errors.New(i18n.T("the address registry did not answer. Check the connection, then try again"))
	}
	defer reply.Body.Close()
	if reply.StatusCode != http.StatusOK {
		return AddressDetail{Names: names}, fmt.Errorf(i18n.T("the address registry has no answer for %s"), ip)
	}
	data, err := io.ReadAll(io.LimitReader(reply.Body, 1<<20))
	if err != nil {
		return AddressDetail{Names: names}, err
	}
	detail, err := readRegistry(data)
	detail.Names = names
	return detail, err
}

type registryEntity struct {
	Roles    []string
	VCard    []json.RawMessage `json:"vcardArray"`
	Entities []registryEntity
}

func (e registryEntity) field(name string) string {
	if len(e.VCard) < 2 {
		return ""
	}
	var fields [][]any
	if json.Unmarshal(e.VCard[1], &fields) != nil {
		return ""
	}
	for _, f := range fields {
		if len(f) > 3 && f[0] == name {
			text, _ := f[3].(string)
			return strings.TrimSpace(text)
		}
	}
	return ""
}

func readRegistry(data []byte) (AddressDetail, error) {
	var reply struct {
		Name, Handle, Country string
		Entities              []registryEntity
	}
	if err := json.Unmarshal(data, &reply); err != nil {
		return AddressDetail{}, errors.New(i18n.T("the address registry sent an answer that could not be read"))
	}
	out := AddressDetail{Network: cmp.Or(reply.Name, reply.Handle), Country: reply.Country}
	var visit func([]registryEntity)
	visit = func(list []registryEntity) {
		for _, e := range list {
			if slices.Contains(e.Roles, "registrant") {
				out.Owner = cmp.Or(out.Owner, e.field("fn"))
			}
			if slices.Contains(e.Roles, "abuse") {
				out.Contact = cmp.Or(out.Contact, e.field("email"))
			}
			visit(e.Entities)
		}
	}
	visit(reply.Entities)
	return out, nil
}
