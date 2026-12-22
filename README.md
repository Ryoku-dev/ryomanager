# RyoManager

RyoManager is Ryoku’s native system manager for Linux. It uses the same navigation, typography, colour roles and motion preferences as Ryoku Settings. Pick Lithic, Material, Adwaita or Fluent in **Settings → Appearance → Style** and every button, menu, list and page takes that style's shapes, spacing and motion. Open windows follow changes to the palette, light or dark mode, contrast, tint, motion preferences.

Press **Ctrl+K** to search pages and processes. **Alt+0** through **Alt+9** open Overview, Performance, Processes, History, Connections, Open files, Services, Startup, Storage and Power respectively. **Alt+A** opens About and **Alt+I** opens Apps & tools. Alt+Left returns to Overview. **Ctrl+F** focuses the filter of Processes, Connections, Services and Apps & tools. Open a folder to see its pages. Select a resource under Performance or choose Drives or Folders under Storage. On smaller windows the menu button opens the same sidebar in a drawer.

## Investigating a slowdown

1. Open **History** and choose a time range and resource. The chart retains the biggest reading in each interval, plus the first and last readings.
2. Select a chart point, drag along the chart, or step between points with the arrow keys. **Hourly map** lets you jump to a peak from the last 30 days. A break in the chart indicates missing data.
3. Check the busiest processes at the selected instant. Sort by CPU, memory or disk. An event opens the matching sample. **Latest** resumes following new readings.
4. **Export CSV** writes the raw resource measurements in the selected interval to a new file. It excludes process names and event labels. Timestamps are UTC, rates are bytes per second, and missing sensor values are blank.

RyoManager records a sample about every 15 seconds while running, including when minimized. It records the union of the top five processes by CPU, private memory and active disk throughput. The events list shows up to 200 recent app starts and exits, resource warnings, power changes and gaps in the selected period. Apps that open and close between observations can be missed.

The private SQLite database lives at `${XDG_STATE_HOME:-$HOME/.local/state}/ryomanager/history.db`. History covers a rolling 30 days. Old records are pruned when the app starts and hourly while running. **Pause recording** persists across restarts. **Clear history** removes the readings, process records and events after confirmation. Closing the app stops collection.

## Managing the system

- **Overview** opens resource graphs and the busiest process groups. **Performance** breaks down CPU, memory, disks, network, GPUs, power and temperatures when exposed by the machine.
- **Processes** supports categories, groups, a flat list and a cross-group parent tree. Searching the tree retains the parents of matching processes. The inspector supports priority changes, suspend, resume and confirmed termination. Process identity includes the Linux start time to catch reused PIDs.
- **Connections** lists TCP and UDP sockets every three seconds and checks each one. Red marks what honest programs do not do: running from a temporary folder or from memory, a shell wired to a remote address, a name that imitates the kernel, a program file anyone can replace, or a port common to remote-control kits and miners. Gold marks what is only worth a look. Select a row to see the program, its package and what started it, then cut the connection, block the address until restart, or end the program. **Find out who runs it** sends only that address to the public registry at rdap.org, and only when pressed. These are signs, not proof, and Linux permissions limit which owners are visible.
- **Open files** checks file descriptors, executables and working directories, and opens the matching process.
- **Services** lists loaded systemd services. Start, stop and restart require confirmation and apply only to the current user's services.
- **Startup** adds, edits and removes the apps, commands and variables Ryoku starts at sign-in, and turns the entries other apps added on or off. A system entry is copied into your account before it is turned off.
- **Storage → Drives** draws each drive as a map of its volumes and unallocated space, and follows drives as they are plugged in. Create a named volume in unallocated space, shrink or grow one, rename, format, check, delete, or safely remove a drive. A drive letter such as `E:` mounts the volume at `/mnt/E` through `/etc/fstab`, so it returns after a restart and never holds up the boot. ext4, Btrfs and NTFS shrink and grow. XFS and F2FS only grow. exFAT and FAT32 keep their size. Changes go through UDisks2 and Polkit. The volume is identified again right before each write, volumes the system runs from can only be resized, and erasing anything requires typing its name.
- **Storage → Folders** measures your home folder, a chosen folder or the whole computer, then opens any folder in the result at once and lists the largest files. It counts allocated blocks and hard links once, stays on one file system and leaves out symlinks and snapshots. Items of yours in the last scan can move to Trash, and Trash can be emptied.
- **Apps & tools** lists everything installed on this computer, whichever package manager put it there: the system's own, the AUR, Flathub, Nixpkgs, npm, PyPI, crates.io and more, through gpk and the Ryoku catalogue. Search it, filter it by kind or by source, see the space of each app with its data and cache, then remove it or clear its cache. Parts of the system have their own filter and no Remove, RyoManager and Ryostore ship with the desktop, and an app other packages need is not removed. An app that was installed by hand lists the files that go before you confirm.
- **Power** shows the charge limit and health when available. Choose a system profile and use Undo or Ctrl+Z within five seconds to restore the previous one. Set the charge limit on supported laptops. Ryoku Settings handles graphics and sleep.
- **History → Power-on time** reads 14 days of hours awake from the system journal. These totals can cover periods outside RyoManager recording. Select a day to inspect resource samples.
- **About** shows the running version, Git revision when available, installed package, channel and repository version. It checks on first visit and on request. **Update** asks Polkit to run the Ryoku package helper for `ryomanager` and verifies the installed version afterward. Reopen the packaged app to run the new version. A separate local build remains unchanged.

The history, process and system tools take inspiration from [Argus](https://github.com/Ray-lea/Argus). This implementation uses Linux procfs, sysfs, systemd, XDG and Ryoku's own desktop interfaces.

## Ryoku and Ryoni

The same executable supports `ryomanager` for the window and `ryoku-manager` for the same readings and changes as commands. `ryomanager --page storage/drives` opens one page. Reports exclude command lines, account names, paths and window titles, and give endpoints only for suspicious connections. Process names, PIDs, service names and installed package information can appear. No MCP server is needed.

```sh
ryoku-manager --help
ryoku-manager status
ryoku-manager processes memory
ryoku-manager process 1234
ryoku-manager events 24h
ryoku-manager history 1h cpu
ryoku-manager at <time-ms>
ryoku-manager services user
ryoku-manager startup
ryoku-manager storage
ryoku-manager apps
ryoku-manager power
ryoku-manager activity
ryoku-manager check-update
ryoku-manager drives
ryoku-manager connections
ryoku-manager end-process 1234
ryoku-manager service restart example.service
ryoku-manager app update ryoku:ryotunes
ryoku-manager block-address 203.0.113.9
```

Use a `time` returned by `history` or `events` for `at`. To end a query at a specific instant, pass a Unix millisecond timestamp as the third argument to `history`. Process CPU uses 100% per logical core.

The matching Ryoku command catalog lists these commands in **Super+K**. Ryoni discovers them from `ryoku agent manifest` when desktop control is enabled and `ryoku-manager` is on PATH. For example, run `ryoku agent search ryomanager` and `ryoku agent run manager.history 24h cpu`, then `ryoku agent run manager.at <time-ms>`. Ending a process, changing a service, changing an app and blocking an address wait for your confirmation in Ryoni. Creating, resizing, formatting and deleting volumes, folder scans, Trash and clearing history stay in the app.

## Rendering

The interface uses Qt Quick and Ryoku’s Lithic components in the same process as the Go backend.
Qt uses its hardware renderer by default.
Use `QT_QUICK_BACKEND=software ryomanager` to force software painting after closing the running app.
The setting applies only to this launch. The software path smears Lithic shapes over the page header while scrolling, because of a Qt bug.

## Releases

RyoManager ships with Ryoku and updates with the desktop. Every push to `main` publishes a stable release and every push to `unstable-dev` a prerelease. Set the first version of a new release line in `VERSION`. Further pushes increment its patch number.

## Development

Install Go 1.25 or newer, Make, C and C++ compilers, pkg-config, Qt 6 Base, SVG and Declarative with their development tools. On Arch the Qt packages are `qt6-base`, `qt6-svg` and `qt6-declarative`. The build embeds the interface, the Lithic module and its fonts into the executable.

```sh
make test
go vet ./...
make build
build/bin/ryomanager --version
scripts/test-window.sh build/bin/ryomanager
build/bin/ryomanager --page apps
```

`make generate` prepares the Qt meta-object code and resources for direct Go commands.
Expose a new backend action in `bindings.go`. Set `XDG_STATE_HOME` to a temporary directory for history tests.
`LITHIC_DESIGN` and `LITHIC_MODE` override the desktop style and mode for development.

`scripts/disk-test.sh` runs disk operations against image files with a private UDisks, bus and `/etc`, and needs sudo. Never test disk changes on a real drive.

The bundled Lithic module keeps its revision and font licences under `ui/vendor`. The sidebar rows, outlines, sheet markings, masthead and illustration layout adapt the Ryoku Hub QML in [Ryoku](https://github.com/Ryoku-dev/ryoku/tree/6167ac55709ef64fa2778f62e717a9b961fa5440/ryoku/hub/quickshell). Hub supplies the credited photographs when installed. RyoManager renders their ordered dither on a worker so the software renderer can display them without a GPU shader.
