package main

import (
	"context"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"time"

	"github.com/aethctl/ryomanager/i18n"
)

// systemFacts is what the system's own package manager says about its packages,
// asked once for all of them. gpk's list has neither.
type systemFacts struct {
	about map[string]string
	parts map[string]bool // what the desktop needs to run
}

func readSystemFacts() systemFacts {
	ask := func(program string, args ...string) string {
		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		cmd := exec.CommandContext(ctx, program, args...)
		cmd.Env = append(os.Environ(), "LC_ALL=C")
		out, _ := cmd.Output()
		return string(out)
	}
	if out := ask("pacman", "-Qi"); out != "" {
		return pacmanFacts(out)
	}
	facts := systemFacts{about: map[string]string{}}
	for line := range strings.Lines(ask("rpm", "-qa", "--qf", `%{NAME}\t%{SUMMARY}\n`)) {
		name, about, _ := strings.Cut(strings.TrimSpace(line), "\t")
		facts.about[name] = about
	}
	// ii ripgrep-15.1.0_1   Search tool that combines the usability of ag with grep
	for line := range strings.Lines(ask("xbps-query", "-l")) {
		if f := strings.Fields(line); len(f) > 2 {
			if dash := strings.LastIndex(f[1], "-"); dash > 0 {
				facts.about[f[1][:dash]] = strings.Join(f[2:], " ")
			}
		}
	}
	return facts
}

func pacmanFacts(out string) systemFacts {
	facts := systemFacts{about: map[string]string{}, parts: map[string]bool{}}
	needs := map[string][]string{}
	provider := map[string]string{}
	bare := func(name string) string {
		if i := strings.IndexAny(name, "<>="); i >= 0 {
			return name[:i]
		}
		return name
	}
	for block := range strings.SplitSeq(out, "\n\n") {
		field := map[string]string{}
		for line := range strings.Lines(block) {
			if key, value, ok := strings.Cut(line, " : "); ok && !strings.HasPrefix(line, " ") {
				field[strings.TrimSpace(key)] = strings.TrimSpace(value)
			}
		}
		name := field["Name"]
		if name == "" {
			continue
		}
		facts.about[name] = field["Description"]
		needs[name] = strings.Fields(field["Depends On"])
		provider[name] = name
		for _, other := range strings.Fields(field["Provides"]) {
			if other = bare(other); provider[other] == "" {
				provider[other] = name
			}
		}
	}
	for next := []string{"ryoku-desktop", "base"}; len(next) > 0; {
		name := provider[bare(next[0])]
		next = next[1:]
		if name != "" && !facts.parts[name] {
			facts.parts[name] = true
			next = append(next, needs[name]...)
		}
	}
	return facts
}

// Managers whose packages can have the name of an unrelated system package.
var languageSources = []string{"npm", "pnpm", "bun", "pip", "pipx", "uv", "cargo", "go", "gem", "mise", "composer"}

// Parts no package asks for, yet the computer does not start, connect or let
// anyone in without them. ryoku-host refuses what the desktop itself needs.
var systemPart = regexp.MustCompile(`^(base|linux|kernel|glibc|systemd|runit|limine|grub|refind|efibootmgr|mkinitcpio|dracut|booster|plymouth|snapper|snap-pac|btrfs-progs|cryptsetup|lvm2|sddm|gdm|lightdm|greetd|hyprland|niri|umbriel|xdg-desktop-portal|nvidia|lib32-nvidia|libva|mesa|lib32-mesa|vulkan|lib32-vulkan|networkmanager|iwd|wpa_supplicant|dhcpcd|wireless-regdb|bluez|pipewire|wireplumber|polkit|sudo|pacman|paru|yay|dnf|dnf5|rpm|xbps|void-repo|flatpak|glazepkg|ryoku)(-|$)|(-ucode|-firmware|-keyring|-mirrorlist)$`)

// Ryoku's own programs, when they were put in the home folder by hand.
var ryokuPart = regexp.MustCompile(`(?i)^(ryo(ku|manager|store|port|ni|tunes|files|walls|gami|vm|ssh|motion)|oni-helper|dev\.ryoku\.)`)

func (r appRecord) systemPart(facts systemFacts) bool {
	switch r.Source {
	case "pacman", "aur", "dnf", "xbps":
		return facts.parts[r.Package] || systemPart.MatchString(strings.ToLower(r.Package)) || r.Package == filepath.Base(os.Getenv("SHELL"))
	case "local":
		return ryokuPart.MatchString(r.Name) || ryokuPart.MatchString(r.DesktopID)
	}
	return false
}

// tools keeps the packages that somebody chose to install. gpk also reports
// the parts of the system's Python and Node, which only the system can change.
func tools(list []appRecord, facts systemFacts, home string) []appRecord {
	named := map[string]bool{}
	for _, r := range list {
		if r.Source != "local" {
			named[r.Name] = true
		}
	}
	mine := userPython(home)
	out := []appRecord{}
	for _, r := range list {
		switch r.Source {
		case "maven": // a build cache
			continue
		case "local":
			// npm, uv and pipx link their programs into the same folder.
			if named[r.Name] {
				continue
			}
		case "pip":
			if !mine[pythonName(r.Name)] {
				continue
			}
		case "npm", "pnpm":
			if _, err := os.Stat(filepath.Join("/usr/lib/node_modules", r.Name)); err == nil && facts.about[r.Name] != "" {
				continue
			}
		}
		r.Package = r.Name
		out = append(out, r)
	}
	return out
}

func pythonName(name string) string {
	return strings.NewReplacer("_", "-", ".", "-").Replace(strings.ToLower(name))
}

func userPython(home string) map[string]bool {
	out := map[string]bool{}
	found, _ := filepath.Glob(filepath.Join(home, ".local/lib/python3*/site-packages/*.dist-info"))
	for _, dir := range found {
		name, _, _ := strings.Cut(filepath.Base(dir), "-")
		out[pythonName(name)] = true
	}
	return out
}

// RemovalPlan is what stands in the way of a removal, and what an app that no
// package manager installed loses.
type RemovalPlan struct {
	Needs []string `json:"needs"`
	Files []string `json:"files"`
}

// AppNeeds asks gpk what removing an app would do, without doing it.
func (a *App) AppNeeds(key string) (RemovalPlan, error) {
	r, err := a.record(key)
	if err != nil || r.own || !r.canRemove() {
		return RemovalPlan{Needs: []string{}, Files: []string{}}, err
	}
	return r.removal()
}

func (r appRecord) removal() (RemovalPlan, error) {
	out := RemovalPlan{Needs: []string{}, Files: []string{}}
	var plan struct {
		Data struct {
			Steps []struct {
				Command    []string
				RequiredBy []string `json:"required_by"`
			}
		}
	}
	err := readReport(&plan, "gpk", "remove", "-m", r.Source, "--json", r.Package)
	for _, step := range plan.Data.Steps {
		out.Needs = append(out.Needs, step.RequiredBy...)
		if i := slices.Index(step.Command, "--"); r.Source == "local" && i >= 0 {
			out.Files = append(out.Files, step.Command[i+1:]...)
		}
		// gpk up to 0.7 cannot remove what `nix profile` or the Store added.
		if r.Source == "nix" && slices.Contains(step.Command, "nix-env") && exists(os.Getenv("HOME")+"/.nix-profile/manifest.json") {
			return out, fmt.Errorf(i18n.T("this gpk cannot remove %s from your Nix profile. Update Ryoku, then try again"), r.Name)
		}
	}
	slices.Sort(out.Needs)
	out.Needs = slices.Compact(out.Needs)
	if r.Source != "local" {
		return out, nil // the package manager itself has the last word
	}
	if err != nil || len(out.Files) == 0 {
		return out, fmt.Errorf(i18n.T("could not find out which files belong to %s, so nothing was removed"), r.Name)
	}
	return out, r.ownsFiles(out.Files)
}

func exists(path string) bool {
	_, err := os.Stat(path)
	return err == nil
}

// Folders many programs live in, beside the ones the desktop shares.
var sharedRoots = append([]string{"bin", "lib", "share", "opt", "node_modules", "uv", "pipx", "steam"}, sharedFolders...)

// ownsFiles refuses a plan that deletes a folder other apps live in. gpk up to
// 0.7 takes all of ~/.local/opt along with the one app it was asked to remove.
func (r appRecord) ownsFiles(files []string) error {
	key := func(name string) string {
		return strings.Map(func(c rune) rune {
			if c == '-' || c == '_' || c == ' ' || c == '.' {
				return -1
			}
			return c
		}, strings.ToLower(name))
	}
	names := []string{key(r.Name), key(strings.TrimSuffix(filepath.Base(r.DesktopID), ".desktop"))}
	for _, file := range files {
		names = append(names, key(strings.TrimSuffix(filepath.Base(file), ".desktop")))
	}
	for i, file := range files {
		info, err := os.Lstat(file)
		if err != nil || !info.IsDir() {
			continue
		}
		folder := strings.ToLower(filepath.Base(file))
		// The folder's own name is in names too, at the same place as in files.
		mine := slices.Delete(slices.Clone(names), i+2, i+3)
		if slices.Contains(sharedRoots, folder) || !slices.ContainsFunc(mine, func(name string) bool {
			return name == key(folder) || len(name) > 2 && strings.HasPrefix(key(folder), name)
		}) {
			return fmt.Errorf(i18n.T("%s shares the folder %s with other programs, so RyoManager leaves it alone. Delete its files by hand"), r.Name, file)
		}
	}
	return nil
}

// OpenStore opens the place to find new apps. Plain `ryostore` is its command
// line and opens nothing.
func (a *App) OpenStore() error {
	cmd := exec.Command("ryostore-app")
	if err := cmd.Start(); err != nil {
		return errors.New(i18n.T("Ryostore is not installed"))
	}
	go cmd.Wait()
	return nil
}

// InstalledIcon draws a listed app. The process list has its own icons.
func (a *App) InstalledIcon(key string) *string {
	r, err := a.record(key)
	if err != nil {
		return nil
	}
	return iconData(r.Icon)
}
