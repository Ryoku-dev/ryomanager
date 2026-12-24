package main

import (
	"bufio"
	"encoding/binary"
	"encoding/hex"
	"errors"
	"net"
	"os"
	"slices"
	"strconv"
	"strings"

	"github.com/aethctl/ryomanager/i18n"
)

type Connection struct {
	Protocol string `json:"protocol"`
	Local    string `json:"local"`
	Remote   string `json:"remote"`
	State    string `json:"state"`
	Owner    *Owner `json:"owner"`
	// "internet", "local network", "this computer", or "open" for a waiting port.
	Reach    string    `json:"reach"`
	Findings []Finding `json:"findings"`
}

func endpoint(raw string) string {
	addr, portHex, ok := strings.Cut(raw, ":")
	if !ok || len(portHex) != 4 || (len(addr) != 8 && len(addr) != 32) {
		return ""
	}
	port, err := strconv.ParseUint(portHex, 16, 16)
	if err != nil {
		return ""
	}
	ip, err := hex.DecodeString(addr)
	if err != nil {
		return ""
	}
	for i := 0; i < len(ip); i += 4 {
		binary.BigEndian.PutUint32(ip[i:], binary.NativeEndian.Uint32(ip[i:]))
	}
	return net.JoinHostPort(net.IP(ip).String(), strconv.Itoa(int(port)))
}

func parseConnection(line, protocol string) (Connection, string, bool) {
	f := strings.Fields(line)
	if len(f) < 10 {
		return Connection{}, "", false
	}
	c := Connection{Protocol: strings.ToUpper(protocol), Local: endpoint(f[1]), Remote: endpoint(f[2])}
	if c.Local == "" || c.Remote == "" {
		return Connection{}, "", false
	}
	c.State = map[string]string{"01": "Established", "02": "Connecting", "03": "Received", "04": "Closing", "05": "Closing", "06": "Time wait", "07": "Closed", "08": "Close wait", "09": "Last ACK", "0A": "Listening", "0B": "Closing"}[f[3]]
	if c.State == "" {
		c.State = "Unknown"
	}
	if strings.HasPrefix(protocol, "udp") && f[3] == "07" {
		c.State = "Bound"
	}
	return c, "socket:[" + f[9] + "]", true
}

func (a *App) Connections() ([]Connection, error) {
	sockets := map[string][]Owner{}
	err := visitHandles(false, func(o Owner, path string) {
		if strings.HasPrefix(path, "socket:[") && !slices.Contains(sockets[path], o) {
			sockets[path] = append(sockets[path], o)
		}
	})
	if err != nil {
		return nil, err
	}
	result := []Connection{}
	available := false
	for _, protocol := range []string{"tcp", "tcp6", "udp", "udp6"} {
		f, err := os.Open("/proc/net/" + protocol)
		if err != nil {
			continue
		}
		available = true
		scan := bufio.NewScanner(f)
		for scan.Scan() {
			c, id, ok := parseConnection(scan.Text(), protocol)
			if !ok {
				continue
			}
			c.Reach, c.Findings = reach(c), []Finding{}
			if len(sockets[id]) == 0 {
				result = append(result, c)
				continue
			}
			for _, owner := range sockets[id] {
				c.Owner = &owner
				c.Findings = suspicion(c, readProgram(owner.PID, id))
				result = append(result, c)
			}
		}
		f.Close()
		if err := scan.Err(); err != nil {
			return nil, err
		}
	}
	if !available {
		return nil, errors.New(i18n.T("socket tables are unavailable for this session"))
	}
	return result, nil
}
