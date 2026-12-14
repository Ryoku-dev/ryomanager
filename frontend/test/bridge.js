// Stands in for the native side, so the pages can be drawn in a plain browser.
// Every name, address and path here is made up.
(() => {
  const GiB = 1024 ** 3;
  const MiB = 1024 ** 2;
  const now = new Date(2026, 4, 12, 14, 30).getTime();
  const wave = (i, low, high) => low + ((Math.sin(i * 0.9) + Math.sin(i * 0.37) + 2) / 4) * (high - low);
  let tick = 0;

  // What the desktop would say. A test changes it and the app follows.
  window.desktop = { design: "lithic", colours: "ryoku", mode: "dark", contrast: "standard", tint: "off", reduce: true, gloss: true };

  const process = (pid, name, cpu, memory, more = {}) => ({
    pid, name, cpu, memory,
    parentPid: 1, startTime: 1000 + pid, startedAt: now / 1000 - 9000, exe: "/usr/bin/" + name.toLowerCase(),
    command: "/usr/bin/" + name.toLowerCase() + " --profile=/home/mika/.config/" + name.toLowerCase() + "/default",
    cwd: "/home/mika", user: "mika", uid: 1000, state: "sleeping", kernelThread: false,
    unit: "app-" + name.toLowerCase() + "@1.service", cpuUser: cpu * 0.7, cpuSystem: cpu * 0.3, memoryKind: "private",
    rss: memory * 1.4, rssAnon: memory * 0.6, rssFile: memory * 0.3, rssShmem: memory * 0.07, swap: memory * 0.03,
    virtual: memory * 6, diskRead: cpu * 9000, diskWrite: cpu * 42000, diskReadTotal: GiB, diskWriteTotal: 2 * GiB,
    gpu: cpu > 10 ? cpu / 3 : 0, gpuMemory: 90 * MiB, gpuIndex: 0, connections: 4,
    energy: cpu > 20 ? "very-high" : cpu > 5 ? "moderate" : "very-low", energyScore: cpu, threads: 24, fds: 312, nice: 0,
    priority: 20, ctxSwitches: 1840221, oomScore: 734, lastCpu: 5, windows: [], ...more,
  });
  const group = (key, category, name, subtitle, members, more = {}) => {
    const sum = (field) => members.reduce((total, member) => total + member[field], 0);
    return {
      key, category, name, subtitle, members, iconKey: null, unit: members[0].unit, leaderPid: members[0].pid,
      instances: 1, windows: members[0].windows, state: members[0].state, cpu: sum("cpu"), memory: sum("memory"),
      memoryKind: "private", diskRead: sum("diskRead"), diskWrite: sum("diskWrite"), gpu: sum("gpu"),
      gpuMemory: sum("gpuMemory"), connections: 4, energy: members[0].energy, energyScore: sum("cpu"),
      threads: sum("threads"), ...more,
    };
  };
  const browser = { id: "1", title: "Release notes for the next version of the desktop", appId: "firefox", workspace: "2", output: "DP-1", focused: true };
  const groups = [
    group("firefox", "apps", "Firefox", "Release notes for the next version of the desktop", [
      process(2210, "firefox", 24.2, 812 * MiB, { state: "running", windows: [browser] }),
      process(2288, "Isolated Web Content", 8.1, 512 * MiB, { parentPid: 2210 }),
      process(2301, "WebExtensions", 1.2, 148 * MiB, { parentPid: 2210, state: "zombie" }),
    ]),
    group("blender", "apps", "Blender", "harbour-scene.blend", [process(3100, "blender", 61.4, 3.1 * GiB, { state: "running" })]),
    group("kitty", "apps", "kitty", "~/projects/harbour", [process(1900, "kitty", 0.7, 88 * MiB), process(1911, "fish", 0, 9 * MiB, { parentPid: 1900 })]),
    group("pipewire", "background", "pipewire", "PipeWire Multimedia Service", [process(1200, "pipewire", 2.1, 24 * MiB)], { unit: "pipewire.service" }),
    group("xdg", "background", "xdg-desktop-portal-hyprland", "Portal service", [process(1260, "xdg-desktop-portal-hyprland", 0, 31 * MiB, { state: "stopped" })]),
    group("kernel", "system", "Kernel", "Kernel threads", [process(2, "kthreadd", 0.3, 0, { kernelThread: true, exe: null, command: "", unit: null, parentPid: null, user: "root" })]),
    group("systemd", "system", "systemd", "System and service manager", [process(1, "systemd", 0.1, 14 * MiB, { user: "root", parentPid: null })]),
  ];

  const sensor = (id, chip, label, temperature, max, critical) => ({ id, chip, label, temperature, max, critical });
  function snapshot() {
    tick++;
    const i = tick;
    const cpu = wave(i, 14, 71);
    const total = 32 * GiB;
    const used = total * 0.46;
    return {
      timestampMs: now + i * 1000, sampleMs: 1000, accent: "", windowsSource: "shell", selfPid: 9000, limits: {},
      system: { hostname: "harbour", os: "Ryoku Linux", kernel: "7.3.6-arch1-1", cpuModel: "AMD Ryzen 7 8840U with Radeon 780M Graphics", logicalCpus: 16, physicalCores: 8 },
      processCount: 412, groups,
      cpu: {
        usage: cpu, user: cpu * 0.7, system: cpu * 0.3, iowait: 1, irq: 0.2,
        cores: Array.from({ length: 16 }, (_, n) => ({ index: n, usage: wave(i + n, 4, 90), freqMhz: 3200 + n * 40, kind: n < 8 ? "performance" : "efficiency" })),
        freqMhz: 3812, maxFreqMhz: 5132, governor: "powersave", loadAvg: [2.41, 1.98, 1.52], uptimeSeconds: 193000,
        processes: 412, threads: 2260, openFiles: 18240, openFilesMax: 9223372, model: "AMD Ryzen 7 8840U with Radeon 780M Graphics",
        sockets: 1, physicalCores: 8, logicalCpus: 16, virtualization: "AMD-V",
        caches: [{ level: "L1", size: "512 KiB" }, { level: "L2", size: "8 MiB" }, { level: "L3", size: "16 MiB" }],
        pressure: { some10: 1.2, some60: 0.8, some300: 0.4, full10: null, full60: null, full300: null },
      },
      memory: {
        total, used, available: total - used, free: total * 0.21, buffers: 0.6 * GiB, cached: 9 * GiB, shared: 0.9 * GiB, dirty: 12 * MiB,
        mapped: 2 * GiB, committed: 21 * GiB, commitLimit: 48 * GiB, swapTotal: 16 * GiB, swapUsed: 1.7 * GiB, swapCached: 40 * MiB, zswap: null,
        pressure: { some10: 0.1, some60: 0, some300: 0, full10: 0, full60: 0, full300: 0 }, limits: {},
      },
      disks: [{
        name: "nvme0n1", model: "Samsung SSD 990 PRO 2TB", kind: "nvme", capacity: 1863 * GiB, readRate: wave(i, 0, 90) * MiB, writeRate: wave(i + 4, 0, 30) * MiB,
        readIops: 420, writeIops: 160, activePercent: wave(i, 2, 45), responseMs: 0.4, readTotal: 820 * GiB, writeTotal: 412 * GiB,
        mounts: [
          { path: "/", fs: "btrfs", used: 611 * GiB, total: 1860 * GiB, system: true },
          { path: "/run/media/mika/Field recordings", fs: "exfat", used: 88 * GiB, total: 238 * GiB, system: false },
        ],
      }],
      networks: [
        { name: "wlan0", kind: "wifi", state: "up", rxRate: wave(i, 1, 12) * MiB, txRate: wave(i + 3, 0, 2) * MiB, rxTotal: 31 * GiB, txTotal: 4 * GiB, ipv4: ["192.0.2.18/24"], ipv6: ["2001:db8::18/64"], mac: "02:00:00:00:00:01", mtu: 1500, speedMbps: 1200, ssid: "Harbour Wi-Fi", signal: 71, frequencyMhz: 5180, driver: "ath12k" },
        { name: "lo", kind: "loopback", state: "up", rxRate: 1200, txRate: 1200, rxTotal: GiB, txTotal: GiB, ipv4: ["127.0.0.1/8"], ipv6: [], mac: null, mtu: 65536, speedMbps: null, ssid: null, signal: null, frequencyMhz: null, driver: null },
      ],
      gpus: [{
        index: 0, name: "AMD Radeon 780M Graphics", vendor: "amd", usage: wave(i + 2, 3, 60), memoryUsage: 34, encoder: null, decoder: null, memoryUsed: 1.4 * GiB,
        memoryTotal: 4 * GiB, temperature: 52, power: 11, powerLimit: null, clockMhz: 1100, memoryClockMhz: 2800, driver: "amdgpu", pstate: null, limits: {},
      }],
      energy: {
        source: "battery", batteryPercent: 64, batteryStatus: "Discharging", batteryPower: wave(i, 8, 19), batteryEnergyNow: 36, batteryEnergyFull: 56,
        batteryEnergyDesign: 61, timeToEmptySeconds: 9400, cycleCount: 112, packagePower: null, limits: { packagePower: "Reading package power needs an administrator." },
      },
      thermal: {
        hotspot: sensor("k10", "k10temp", "Tctl", 61 + (i % 3), 95, 105),
        sensors: [sensor("k10", "k10temp", "Tctl", 61 + (i % 3), 95, 105), sensor("nvme", "nvme", "Composite", 44, 83, 87), sensor("wifi", "ath12k_hwmon", "Wireless", 47, null, null)],
      },
    };
  }

  const hour = 3600000;
  const readings = (count, until, span) =>
    Array.from({ length: count }, (_, i) => ({
      time: until - span + (span * (i + 1)) / count, cpu: wave(i, 6, 88), memory: wave(i, 38, 61), disk: wave(i, 0, 60) * MiB, network: wave(i, 0, 9) * MiB,
      gpu: wave(i, 0, 50), temperature: wave(i, 44, 83), battery: 100 - i / 2, processes: 400 + (i % 13),
    }));
  const region = (more) => ({
    id: "", device: "", kind: "volume", offset: 0, size: 0, uuid: "", label: "", letter: "", fs: "", used: 0, available: 0, mounts: [], system: false,
    min: 0, max: 0, fixed: "", offline: false, canCheck: false, ...more,
  });
  const drives = () => [
    {
      id: "d1", device: "nvme0n1", name: "Samsung SSD 990 PRO 2TB", bus: "nvme", size: 1863 * GiB, table: "gpt", system: true, removable: false, canEject: false, readOnly: false, health: "good",
      regions: [
        region({ id: "p1", device: "nvme0n1p1", offset: 1, size: GiB, fs: "vfat", label: "BOOT", used: 0.2 * GiB, available: 0.8 * GiB, mounts: ["/boot"], system: true, min: GiB, max: GiB }),
        region({ id: "p2", device: "nvme0n1p2", offset: 2, size: 1400 * GiB, fs: "btrfs", used: 611 * GiB, available: 789 * GiB, mounts: ["/"], system: true, min: 640 * GiB, max: 1862 * GiB }),
        region({ kind: "free", offset: 3, size: 462 * GiB }),
      ],
    },
    {
      id: "d2", device: "sdb", name: "Extreme Portable", bus: "usb", size: 256 * GiB, table: "gpt", system: false, removable: true, canEject: true, readOnly: false, health: "failing",
      regions: [region({ id: "p3", device: "sdb1", offset: 1, size: 256 * GiB, fs: "exfat", label: "Field recordings", letter: "E", used: 241 * GiB, available: 15 * GiB, mounts: ["/run/media/mika/Field recordings"], min: 256 * GiB, max: 256 * GiB, canCheck: true })],
    },
  ];
  const owner = (pid, name) => ({ pid, startTime: 1000 + pid, name });
  const connection = (protocol, local, remote, state, reach, program, findings = []) => ({ protocol, local, remote, state, reach, owner: program, findings });
  const power = { profiles: ["power-saver", "balanced", "performance"], active_profile: "balanced", aspm_supported: true, aspm: "default", graphics: "Integrated", charge_limit_supported: true, charge_limit: 80 };
  const folder = (path) => ({
    path, root: "/home/mika", entries: 42, skipped: 2, files: 48211, bytes: 212 * GiB, volume: 611 * GiB, seconds: 3.4,
    items: [["Pictures", 94], ["Projects", 61], ["Field recordings from the harbour, spring 2026", 33], [".cache", 12], ["Downloads", 8]].map(([name, size], i) => ({ name, directory: true, bytes: size * GiB, files: 9000 - i * 811, skipped: i === 3 ? 2 : 0, modified: now, canTrash: i !== 3 })),
    largest: [{ path: "/home/mika/Projects/harbour/harbour-scene-final-render.mkv", bytes: 18 * GiB, modified: now, canTrash: true }],
  });
  const updates = { id: "ryomanager", installed: true, version: "0.4.1-1", latest: "0.5.0-1", channel: "stable", update: true, packaged: true };

  const reply = {
    Appearance: () => JSON.stringify(window.desktop),
    StartPage: () => "",
    Snapshot: snapshot,
    AppIcon: () => null,
    ProcessDetail: (pid) => groups.flatMap((entry) => entry.members).find((member) => member.pid === pid),
    Plate: () => "",
    History: (period, metric, end) => ({
      recording: true, points: readings(90, end || now, hour),
      events: [
        { time: now - 900000, kind: "warning", label: "Processor above 90% for two minutes" },
        { time: now - 1800000, kind: "start", label: "Blender started" },
        { time: now - 2400000, kind: "stop", label: "xdg-desktop-portal-hyprland stopped" },
      ],
    }),
    InspectFrame: (time) => ({
      reading: { ...readings(90, now, hour)[40], time },
      tasks: groups.slice(0, 5).map((entry) => ({ pid: entry.leaderPid, name: entry.name, cpu: entry.cpu, memory: entry.memory, disk: entry.diskWrite, threads: 12 })),
    }),
    HourlyPeaks: () => Array.from({ length: 300 }, (_, i) => ({ time: Date.now() - i * hour * 2.3, value: wave(i, 5, 95) })),
    Activity: () => ({ source: "journal", since: "2026-04-28", boots: 31, days: Array.from({ length: 14 }, (_, i) => ({ date: "2026-05-" + String(i + 1).padStart(2, "0"), hours: wave(i, 1, 14) })) }),
    ExportHistory: () => "Saved to /home/mika/Documents/ryomanager-1h.csv",
    Power: () => power,
    SetPowerProfile: (from, to) => ({ ...power, active_profile: to }),
    SetChargeLimit: (limit) => ({ ...power, charge_limit: limit }),
    CheckUpdate: () => updates,
    Update: () => updates,
    Version: () => "0.4.1 (bdec934)",
    Services: () => [
      { unit: "pipewire.service", description: "PipeWire Multimedia Service", active: "active", sub: "running" },
      { unit: "app-org.kde.kdeconnect.daemon@autostart.service", description: "KDE Connect", active: "active", sub: "running" },
      { unit: "backup-field-recordings.service", description: "Copy field recordings to the harbour server every night", active: "failed", sub: "failed" },
      { unit: "gnome-keyring-daemon.service", description: "GNOME Keyring daemon", active: "inactive", sub: "dead" },
    ],
    StartupApps: () => ({
      editable: true, commands: ["firefox", "/usr/bin/kitty --session=/home/mika/.config/kitty/harbour.session"], variables: [{ key: "EDITOR", value: "helix" }],
      entries: [
        { file: "a.desktop", name: "KDE Connect", source: "System", enabled: true, foreign: false },
        { file: "b.desktop", name: "Nextcloud desktop sync client", source: "User", enabled: false, foreign: false },
      ],
    }),
    LaunchChoices: () => [{ name: "Firefox", command: "firefox" }, { name: "Files", command: "nautilus" }],
    FileUsers: () => [owner(2210, "firefox"), owner(3100, "blender")],
    ChoosePath: () => "/home/mika/Projects/harbour",
    Disks: () => ({ disks: drives(), filesystems: ["ext4", "btrfs", "exfat"], letters: ["F", "G"] }),
    ScanFolder: () => folder("/home/mika"),
    OpenScan: (id, path) => folder(path),
    Trash: () => ({ bytes: 3.2 * GiB, items: 41 }),
    Applications: () => ({
      total: 61 * GiB, count: 212, unknown: 3, updates: 2, partial: false,
      apps: [
        { key: "blender", canRemove: true, summary: "A fully integrated 3D graphics creation suite", name: "Blender", package: "blender", source: "Arch", version: "4.5.1-2", bytes: 1.1 * GiB, update: false },
        { key: "firefox", canRemove: true, summary: "Fast, private and safe web browser", name: "Firefox", package: "firefox", source: "Arch", version: "151.0-1", bytes: 290 * MiB, update: true },
        { key: "ryotunes", canRemove: true, summary: "Ryoku's music player", name: "Ryotunes", package: "ryotunes", source: "Ryoku", version: "1.2.0-1", bytes: 48 * MiB, update: true },
        { key: "org.gnome.SoundRecorder", canRemove: true, summary: "Record your voice", name: "Sound Recorder with a long descriptive name", package: "org.gnome.SoundRecorder", source: "Flatpak", version: "43", bytes: 12 * MiB, update: false },
      ],
    }),
    AppData: () => [{ key: "blender", data: 800 * MiB, cache: 2.1 * GiB }, { key: "firefox", data: 1.9 * GiB, cache: 700 * MiB }],
    AppJob: () => null,
    AppNeeds: () => [],
    Connections: () => [
      connection("TCP", "0.0.0.0:22", "0.0.0.0:0", "Listening", "open", null, [{ level: "notice", text: "Other devices can reach this port." }]),
      connection("TCP", "192.0.2.18:51022", "203.0.113.9:4444", "Established", "internet", owner(4100, "kworkerd"), [{ level: "alert", text: "Its name imitates the kernel, and it runs from a temporary folder." }]),
      connection("TCP", "192.0.2.18:48122", "198.51.100.24:443", "Established", "internet", owner(2210, "firefox")),
      connection("TCP", "[2001:db8::18]:48128", "[2001:db8:ffff:22:8a2e:370:7334:1]:443", "Established", "internet", owner(2288, "Isolated Web Content")),
      connection("UDP", "127.0.0.1:53", "0.0.0.0:0", "Bound", "this computer", owner(1300, "systemd-resolved")),
    ],
    Blocked: () => ["203.0.113.77"],
    ConnectionProgram: () => ({ exe: "/tmp/.x/kworkerd", command: "/tmp/.x/kworkerd -q", package: "", user: "mika", parents: ["bash", "kitty"], started: now / 1000 - 300, changed: now / 1000 - 400 }),
    LookUpAddress: () => ({ names: ["edge.example.net"], network: "203.0.113.0/24", owner: "Example Networks", country: "NL", contact: "abuse@example.net" }),
  };

  const call = (name) => async (...args) => reply[name]?.(...args);
  const App = new Proxy({}, { get: (_, name) => call(name) });
  window.go = { main: { App } };
  window.runtime = new Proxy({}, { get: () => () => () => {} });
})();
