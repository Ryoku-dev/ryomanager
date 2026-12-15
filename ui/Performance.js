.import "Format.js" as F

function percent(value) { return value == null ? "" : F.percent(value) }
function watts(value) { return value == null ? "" : value.toFixed(value < 10 ? 2 : 1) + " W" }
function degrees(value) { return value == null ? "" : value.toFixed(1) + " °C" }
function frequency(value) {
    if (value == null) return ""
    return value >= 1000 ? (value / 1000).toFixed(2) + " GHz" : Math.round(value) + " MHz"
}
function pressure(value) {
    return value ? value.some10.toFixed(2) + "% / " + value.some60.toFixed(2) + "%" : ""
}
function virtual(n) { return n.kind === "virtual" || n.kind === "loopback" }
function online(n) {
    return /(^|\s)(up|connected|activated|routable)(\s|$)/i.test(n.state)
        || (virtual(n) && !/down|notpresent|lowerlayerdown/i.test(n.state))
}

function resources(s) {
    const list = [{id: "cpu", label: "CPU"}, {id: "memory", label: "Memory"}]
    for (const disk of s.disks || [])
        list.push({id: "disk:" + disk.name, label: disk.name})
    const nets = (s.networks || []).filter(online)
    for (const n of nets.filter(n => !virtual(n)))
        list.push({id: "network:" + n.name, label: n.name})
    if (nets.some(virtual))
        list.push({id: "network:other", label: "Virtual networks"})
    for (const gpu of s.gpus || [])
        list.push({id: "gpu:" + gpu.index, label: "GPU " + (gpu.index + 1)})
    list.push({id: "energy", label: "Energy"}, {id: "thermals", label: "Thermals"})
    return list
}

// Each series follows the device identity across hotplug and enumeration changes.
function describe(s, samples, resource, mode) {
    const fields = [], graphs = [], rows = []
    let title = resource.label, note = "", rowTitle = "", why = "", rank, format = F.percent
    let limits = s.limits || {}
    function add(label, value, key) {
        fields.push({label, value: value || limits[key] || "Unavailable"})
    }
    function plot(label, get, unit, max = 100) {
        const series = samples.map(get)
        const current = get(s)
        if (current != null || series.some(v => v != null))
            graphs.push({label, value: current == null ? "Unavailable" : unit(current), series, max})
    }
    const id = resource.id
    const item = id.slice(id.indexOf(":") + 1)
    switch (id.split(":")[0]) {
    case "cpu": {
        const c = s.cpu
        title = c.model || "Processor"
        if (mode === 0) {
            plot("Overall utilization", x => x.cpu.usage, percent)
        } else if (mode === 1) {
            plot("User", x => x.cpu.user, percent)
            plot("Kernel", x => x.cpu.system, percent)
        } else {
            // Take the fast path for consecutive IDs, but keep offline CPUs distinct.
            for (const core of c.cores || []) {
                const kind = core.kind === "performance" ? "P-core" : core.kind === "efficiency" ? "E-core" : ""
                const index = core.index
                plot(["CPU " + index, kind, frequency(core.freqMhz)].filter(Boolean).join(" · "), x => {
                    const cores = x.cpu.cores || []
                    return cores[index]?.index === index ? cores[index].usage : cores.find(k => k.index === index)?.usage
                }, percent)
            }
            if (!graphs.length) note = "No logical processor readings yet."
        }
        add("Utilization", percent(c.usage))
        add("Speed", frequency(c.freqMhz), "cpu.freqMhz")
        add("Maximum speed", frequency(c.maxFreqMhz), "cpu.maxFreqMhz")
        add("Governor", c.governor, "cpu.governor")
        add("Processes", F.number(c.processes))
        add("Threads", F.number(c.threads))
        add("Open files", c.openFiles == null ? "" : F.number(c.openFiles)
            + (c.openFilesMax && c.openFilesMax <= 1e9 ? " / " + F.number(c.openFilesMax) : ""), "cpu.openFiles")
        add("Uptime", F.duration(c.uptimeSeconds))
        add("Load · 1 / 5 / 15 min", c.loadAvg.map(v => v.toFixed(2)).join(" / "))
        add("Sockets · cores", c.sockets + " · " + c.physicalCores)
        add("Logical processors", F.number(c.logicalCpus))
        add("Virtualization", c.virtualization, "cpu.virtualization")
        for (const cache of c.caches || []) add(cache.level + " cache", cache.size)
        if (!c.caches?.length) add("CPU caches", "", "cpu.caches")
        add("Pressure · 10 / 60 s", pressure(c.pressure), "cpu.pressure")
        add("User / kernel / I/O wait", [c.user, c.system, c.iowait].map(percent).join(" / "))
        rank = g => g.cpu
        break
    }
    case "memory": {
        const m = s.memory
        limits = m.limits || {}
        title = "Memory · " + F.bytes(m.total) + " installed"
        plot("Physical memory", x => x.memory.total ? 100 * x.memory.used / x.memory.total : null, percent)
        plot("Swap", x => x.memory.swapTotal ? 100 * x.memory.swapUsed / x.memory.swapTotal : null, percent)
        add("In use", F.bytes(m.used))
        add("Available", F.bytes(m.available))
        add("Free", F.bytes(m.free))
        add("Committed", F.bytes(m.committed) + " / " + F.bytes(m.commitLimit))
        add("Cached", F.bytes(m.cached))
        add("Buffers", F.bytes(m.buffers))
        add("Shared", F.bytes(m.shared))
        add("Dirty", F.bytes(m.dirty))
        add("Mapped", F.bytes(m.mapped))
        add("Swap", m.swapTotal > 0 ? F.bytes(m.swapUsed) + " / " + F.bytes(m.swapTotal) : "Not configured")
        add("Swap cache", F.bytes(m.swapCached))
        add("Zswap", m.zswap == null ? "" : F.bytes(m.zswap), "zswap")
        add("Pressure · 10 / 60 s", pressure(m.pressure), "pressure")
        note = limits.hardware || limits.dimm || "Memory speed and slot details require elevated access."
        rank = g => g.memory
        format = F.bytes
        break
    }
    case "disk": {
        const disk = x => (x.disks || []).find(d => d.name === item)
        const d = disk(s)
        title = d.name + " · " + (d.model || d.kind.toUpperCase())
        plot("Active time", x => disk(x)?.activePercent, percent)
        plot("Read", x => disk(x)?.readRate, F.rate, 0)
        plot("Write", x => disk(x)?.writeRate, F.rate, 0)
        add("Response time", d.responseMs == null ? "" : d.responseMs.toFixed(1) + " ms", "disk." + d.name + ".responseMs")
        add("Read operations", d.readIops.toFixed(1) + " IOPS")
        add("Write operations", d.writeIops.toFixed(1) + " IOPS")
        add("Capacity", F.bytes(d.capacity))
        add("Type", d.kind.toUpperCase())
        add("Model", d.model, "disk." + d.name + ".model")
        add("Total read", F.bytes(d.readTotal))
        add("Total written", F.bytes(d.writeTotal))
        rowTitle = "Mounted volumes"
        for (const m of d.mounts || [])
            rows.push({title: m.path, detail: m.fs, value: F.bytes(m.used) + " / " + F.bytes(m.total)})
        rank = g => g.diskRead == null && g.diskWrite == null ? null : (g.diskRead || 0) + (g.diskWrite || 0)
        format = F.rate
        why = "Disk counters are unavailable for these processes."
        break
    }
    case "network": {
        const nets = s.networks.filter(n => item === "other" ? virtual(n) && online(n) : n.name === item)
        const names = nets.map(n => n.name)
        const total = (x, key) => {
            const adapters = (x.networks || []).filter(n => names.includes(n.name))
            return adapters.length ? adapters.reduce((sum, n) => sum + n[key], 0) : null
        }
        title = names.join(", ") + " · " + F.rate(total(s, "rxRate") + total(s, "txRate"))
        plot("Receive", x => total(x, "rxRate"), F.rate, 0)
        plot("Send", x => total(x, "txRate"), F.rate, 0)
        add("Total received", F.bytes(total(s, "rxTotal")))
        add("Total sent", F.bytes(total(s, "txTotal")))
        for (const n of nets) {
            const prefix = "network." + n.name + "."
            add(n.name, (n.kind === "wifi" ? "Wi-Fi" : n.kind) + " · " + n.state)
            if (n.kind === "wifi") {
                add("Wi-Fi network", n.ssid, prefix + "ssid")
                add("Signal", percent(n.signal), prefix + "signal")
                add("Frequency", frequency(n.frequencyMhz), prefix + "frequency")
            }
            add("Link speed", n.speedMbps == null ? "" : F.number(n.speedMbps) + " Mbps", prefix + "speed")
            add("IPv4", (n.ipv4 || []).join(", ") || "None")
            add("IPv6", (n.ipv6 || []).join(", ") || "None")
            add("MAC address", n.mac, prefix + "mac")
            add("MTU", n.mtu == null ? "" : F.number(n.mtu), prefix + "mtu")
            add("Driver", n.driver, prefix + "driver")
        }
        why = "Linux does not expose per-process network byte counters here."
        break
    }
    case "gpu": {
        const gpu = x => (x.gpus || []).find(g => g.index === Number(item))
        const g = gpu(s)
        limits = g.limits || {}
        title = resource.label + " · " + g.name
        plot("3D utilization", x => gpu(x)?.usage, percent)
        plot("GPU memory", x => gpu(x)?.memoryUsage, percent)
        plot("Encoder", x => gpu(x)?.encoder, percent)
        plot("Decoder", x => gpu(x)?.decoder, percent)
        if (g.usage == null) note = limits.gpuUsage || limits.usage || "The graphics driver does not report utilization."
        add("Vendor", g.vendor.toUpperCase())
        add("Driver", g.driver, "driver")
        add("VRAM", g.memoryUsed == null || g.memoryTotal == null ? "" : F.bytes(g.memoryUsed) + " / " + F.bytes(g.memoryTotal), "gpuMemory")
        add("Temperature", degrees(g.temperature), "gpuTemperature")
        add("Power", g.power == null ? "" : watts(g.power) + (g.powerLimit == null ? "" : " / " + watts(g.powerLimit)), "power")
        add("Graphics clock", frequency(g.clockMhz), "clock")
        add("Memory clock", frequency(g.memoryClockMhz), "memoryClock")
        add("Performance state", g.pstate, "pstate")
        add("Encoder", percent(g.encoder), "encoder")
        add("Decoder", percent(g.decoder), "decoder")
        rank = group => {
            const members = (group.members || []).filter(p => p.gpuIndex === g.index && p.gpu != null)
            return members.length ? members.reduce((sum, p) => sum + p.gpu, 0) : null
        }
        why = "Per-process GPU engine readings are unavailable."
        break
    }
    case "energy": {
        const e = s.energy
        limits = e.limits || {}
        const source = e.source === "ac" ? "AC power" : e.source === "battery" ? "Battery" : "Power source unknown"
        title = [source, e.batteryStatus].filter(Boolean).join(" · ")
        plot("Battery draw", x => x.energy.batteryPower, watts, 0)
        plot("Package power", x => x.energy.packagePower, watts, 0)
        add("Battery", percent(e.batteryPercent), "battery")
        add("Status", e.batteryStatus, "batteryStatus")
        add("Battery draw", watts(e.batteryPower), "batteryPower")
        add("Time remaining", e.timeToEmptySeconds == null ? "" : F.duration(e.timeToEmptySeconds), "timeToEmpty")
        add("Battery health", e.batteryEnergyFull != null && e.batteryEnergyDesign > 0
            ? percent(100 * e.batteryEnergyFull / e.batteryEnergyDesign)
                + " · " + e.batteryEnergyFull.toFixed(1) + " / " + e.batteryEnergyDesign.toFixed(1) + " Wh"
            : "", "batteryHealth")
        add("Cycles", e.cycleCount == null ? "" : String(e.cycleCount), "cycleCount")
        add("Package power", watts(e.packagePower), "packagePower")
        rank = g => g.energyScore
        format = n => n === 0 ? "Idle" : n.toFixed(1) + " impact"
        note = "Energy impact estimates each process group’s CPU, graphics and disk activity."
        break
    }
    case "thermals": {
        const hot = s.thermal.hotspot
        title = hot ? "Hotspot · " + hot.chip + " · " + hot.label : "Thermals"
        if (hot) {
            plot("Hotspot", x => (x.thermal.sensors || []).find(t => t.id === hot.id)?.temperature, degrees, 0)
            add("Maximum", degrees(hot.max), "thermal." + hot.id + ".max")
            add("Critical", degrees(hot.critical), "thermal." + hot.id + ".critical")
        } else note = limits["thermal.hotspot"] || "No hotspot sensor was found."
        rowTitle = "Temperature sensors"
        for (const sensor of s.thermal.sensors || [])
            rows.push({title: sensor.label + " · " + sensor.chip,
                       detail: "Max " + (degrees(sensor.max) || "—") + " · Critical " + (degrees(sensor.critical) || "—"),
                       value: degrees(sensor.temperature)})
        why = "Sensors cannot attribute heat to individual processes."
        break
    }
    }
    const leaders = rank ? (s.groups || []).map(g => ({group: g, value: rank(g)}))
                   .filter(entry => entry.value != null).sort((a, b) => b.value - a.value).slice(0, 5)
                   .map(e => ({group: e.group, value: format(e.value)})) : []
    return {title, fields, graphs, note, rowTitle, rows, leaders, why}
}
