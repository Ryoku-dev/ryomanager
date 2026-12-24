.import "Format.js" as F
.import Lithic as L

// marks a word for Words.qml; it is translated where it is shown
function N(s) { return s }
// sysfs battery states, as the kernel spells them
const batteryWords = [N("Charging"), N("Discharging"), N("Full"), N("Not charging"), N("Unknown")]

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
    const list = [{id: "cpu", label: "CPU"}, {id: "memory", label: L.Lithic.tr("Memory")}]
    for (const disk of s.disks || [])
        list.push({id: "disk:" + disk.name, label: disk.name})
    const nets = (s.networks || []).filter(online)
    for (const n of nets.filter(n => !virtual(n)))
        list.push({id: "network:" + n.name, label: n.name})
    if (nets.some(virtual))
        list.push({id: "network:other", label: L.Lithic.tr("Virtual networks")})
    for (const gpu of s.gpus || [])
        list.push({id: "gpu:" + gpu.index, label: "GPU " + (gpu.index + 1)})
    list.push({id: "energy", label: L.Lithic.tr("Energy")}, {id: "thermals", label: L.Lithic.tr("Thermals")})
    return list
}

// Each series follows the device identity across hotplug and enumeration changes.
function describe(s, samples, resource, mode) {
    const fields = [], graphs = [], rows = []
    let title = resource.label, note = "", rowTitle = "", why = "", rank, format = F.percent
    let limits = s.limits || {}
    function add(label, value, key) {
        fields.push({label, value: value || limits[key] || L.Lithic.tr("Unavailable")})
    }
    function plot(label, get, unit, max = 100) {
        const series = samples.map(get)
        const current = get(s)
        if (current != null || series.some(v => v != null))
            graphs.push({label, value: current == null ? L.Lithic.tr("Unavailable") : unit(current), series, max})
    }
    const id = resource.id
    const item = id.slice(id.indexOf(":") + 1)
    switch (id.split(":")[0]) {
    case "cpu": {
        const c = s.cpu
        title = c.model || L.Lithic.tr("Processor")
        if (mode === 0) {
            plot(L.Lithic.tr("Overall utilization"), x => x.cpu.usage, percent)
        } else if (mode === 1) {
            plot(L.Lithic.tr("User"), x => x.cpu.user, percent)
            plot(L.Lithic.tr("Kernel"), x => x.cpu.system, percent)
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
            if (!graphs.length) note = L.Lithic.tr("No logical processor readings yet.")
        }
        add(L.Lithic.tr("Utilization"), percent(c.usage))
        add(L.Lithic.tr("Speed"), frequency(c.freqMhz), "cpu.freqMhz")
        add(L.Lithic.tr("Maximum speed"), frequency(c.maxFreqMhz), "cpu.maxFreqMhz")
        add(L.Lithic.tr("Governor"), c.governor, "cpu.governor")
        add(L.Lithic.tr("Processes"), F.number(c.processes))
        add(L.Lithic.tr("Threads"), F.number(c.threads))
        add(L.Lithic.tr("Open files"), c.openFiles == null ? "" : F.number(c.openFiles)
            + (c.openFilesMax && c.openFilesMax <= 1e9 ? " / " + F.number(c.openFilesMax) : ""), "cpu.openFiles")
        add(L.Lithic.tr("Uptime"), F.duration(c.uptimeSeconds))
        add(L.Lithic.tr("Load · 1 / 5 / 15 min"), c.loadAvg.map(v => v.toFixed(2)).join(" / "))
        add(L.Lithic.tr("Sockets · cores"), c.sockets + " · " + c.physicalCores)
        add(L.Lithic.tr("Logical processors"), F.number(c.logicalCpus))
        add(L.Lithic.tr("Virtualization"), c.virtualization, "cpu.virtualization")
        for (const cache of c.caches || []) add(L.Lithic.tr("%1 cache").arg(cache.level), cache.size)
        if (!c.caches?.length) add(L.Lithic.tr("CPU caches"), "", "cpu.caches")
        add(L.Lithic.tr("Pressure · 10 / 60 s"), pressure(c.pressure), "cpu.pressure")
        add(L.Lithic.tr("User / kernel / I/O wait"), [c.user, c.system, c.iowait].map(percent).join(" / "))
        rank = g => g.cpu
        break
    }
    case "memory": {
        const m = s.memory
        limits = m.limits || {}
        title = L.Lithic.tr("Memory · %1 installed").arg(F.bytes(m.total))
        plot(L.Lithic.tr("Physical memory"), x => x.memory.total ? 100 * x.memory.used / x.memory.total : null, percent)
        plot(L.Lithic.tr("Swap"), x => x.memory.swapTotal ? 100 * x.memory.swapUsed / x.memory.swapTotal : null, percent)
        add(L.Lithic.tr("In use"), F.bytes(m.used))
        add(L.Lithic.tr("Available"), F.bytes(m.available))
        add(L.Lithic.tr("Free"), F.bytes(m.free))
        add(L.Lithic.tr("Committed"), F.bytes(m.committed) + " / " + F.bytes(m.commitLimit))
        add(L.Lithic.tr("Cached"), F.bytes(m.cached))
        add(L.Lithic.tr("Buffers"), F.bytes(m.buffers))
        add(L.Lithic.tr("Shared"), F.bytes(m.shared))
        add(L.Lithic.tr("Dirty"), F.bytes(m.dirty))
        add(L.Lithic.tr("Mapped"), F.bytes(m.mapped))
        add(L.Lithic.tr("Swap"), m.swapTotal > 0 ? F.bytes(m.swapUsed) + " / " + F.bytes(m.swapTotal) : L.Lithic.tr("Not configured"))
        add(L.Lithic.tr("Swap cache"), F.bytes(m.swapCached))
        add(L.Lithic.tr("Zswap"), m.zswap == null ? "" : F.bytes(m.zswap), "zswap")
        add(L.Lithic.tr("Pressure · 10 / 60 s"), pressure(m.pressure), "pressure")
        note = limits.hardware || limits.dimm || L.Lithic.tr("Memory speed and slot details require elevated access.")
        rank = g => g.memory
        format = F.bytes
        break
    }
    case "disk": {
        const disk = x => (x.disks || []).find(d => d.name === item)
        const d = disk(s)
        title = d.name + " · " + (d.model || d.kind.toUpperCase())
        plot(L.Lithic.tr("Active time"), x => disk(x)?.activePercent, percent)
        plot(L.Lithic.tr("Read"), x => disk(x)?.readRate, F.rate, 0)
        plot(L.Lithic.tr("Write"), x => disk(x)?.writeRate, F.rate, 0)
        add(L.Lithic.tr("Response time"), d.responseMs == null ? "" : d.responseMs.toFixed(1) + " ms", "disk." + d.name + ".responseMs")
        add(L.Lithic.tr("Read operations"), d.readIops.toFixed(1) + " IOPS")
        add(L.Lithic.tr("Write operations"), d.writeIops.toFixed(1) + " IOPS")
        add(L.Lithic.tr("Capacity"), F.bytes(d.capacity))
        add(L.Lithic.tr("Type"), d.kind.toUpperCase())
        add(L.Lithic.tr("Model"), d.model, "disk." + d.name + ".model")
        add(L.Lithic.tr("Total read"), F.bytes(d.readTotal))
        add(L.Lithic.tr("Total written"), F.bytes(d.writeTotal))
        rowTitle = L.Lithic.tr("Mounted volumes")
        for (const m of d.mounts || [])
            rows.push({title: m.path, detail: m.fs, value: F.bytes(m.used) + " / " + F.bytes(m.total)})
        rank = g => g.diskRead == null && g.diskWrite == null ? null : (g.diskRead || 0) + (g.diskWrite || 0)
        format = F.rate
        why = L.Lithic.tr("Disk counters are unavailable for these processes.")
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
        plot(L.Lithic.tr("Receive"), x => total(x, "rxRate"), F.rate, 0)
        plot(L.Lithic.tr("Send"), x => total(x, "txRate"), F.rate, 0)
        add(L.Lithic.tr("Total received"), F.bytes(total(s, "rxTotal")))
        add(L.Lithic.tr("Total sent"), F.bytes(total(s, "txTotal")))
        for (const n of nets) {
            const prefix = "network." + n.name + "."
            add(n.name, (n.kind === "wifi" ? "Wi-Fi" : n.kind) + " · " + n.state)
            if (n.kind === "wifi") {
                add(L.Lithic.tr("Wi-Fi network"), n.ssid, prefix + "ssid")
                add(L.Lithic.tr("Signal"), percent(n.signal), prefix + "signal")
                add(L.Lithic.tr("Frequency"), frequency(n.frequencyMhz), prefix + "frequency")
            }
            add(L.Lithic.tr("Link speed"), n.speedMbps == null ? "" : F.number(n.speedMbps) + " Mbps", prefix + "speed")
            add(L.Lithic.tr("IPv4"), (n.ipv4 || []).join(", ") || L.Lithic.tr("None"))
            add(L.Lithic.tr("IPv6"), (n.ipv6 || []).join(", ") || L.Lithic.tr("None"))
            add(L.Lithic.tr("MAC address"), n.mac, prefix + "mac")
            add(L.Lithic.tr("MTU"), n.mtu == null ? "" : F.number(n.mtu), prefix + "mtu")
            add(L.Lithic.tr("Driver"), n.driver, prefix + "driver")
        }
        why = L.Lithic.tr("Linux does not expose per-process network byte counters here.")
        break
    }
    case "gpu": {
        const gpu = x => (x.gpus || []).find(g => g.index === Number(item))
        const g = gpu(s)
        limits = g.limits || {}
        title = resource.label + " · " + g.name
        plot(L.Lithic.tr("3D utilization"), x => gpu(x)?.usage, percent)
        plot(L.Lithic.tr("GPU memory"), x => gpu(x)?.memoryUsage, percent)
        plot(L.Lithic.tr("Encoder"), x => gpu(x)?.encoder, percent)
        plot(L.Lithic.tr("Decoder"), x => gpu(x)?.decoder, percent)
        if (g.usage == null) note = limits.gpuUsage || limits.usage || L.Lithic.tr("The graphics driver does not report utilization.")
        add(L.Lithic.tr("Vendor"), g.vendor.toUpperCase())
        add(L.Lithic.tr("Driver"), g.driver, "driver")
        add(L.Lithic.tr("VRAM"), g.memoryUsed == null || g.memoryTotal == null ? "" : F.bytes(g.memoryUsed) + " / " + F.bytes(g.memoryTotal), "gpuMemory")
        add(L.Lithic.tr("Temperature"), degrees(g.temperature), "gpuTemperature")
        add(L.Lithic.tr("Power"), g.power == null ? "" : watts(g.power) + (g.powerLimit == null ? "" : " / " + watts(g.powerLimit)), "power")
        add(L.Lithic.tr("Graphics clock"), frequency(g.clockMhz), "clock")
        add(L.Lithic.tr("Memory clock"), frequency(g.memoryClockMhz), "memoryClock")
        add(L.Lithic.tr("Performance state"), g.pstate, "pstate")
        add(L.Lithic.tr("Encoder"), percent(g.encoder), "encoder")
        add(L.Lithic.tr("Decoder"), percent(g.decoder), "decoder")
        rank = group => {
            const members = (group.members || []).filter(p => p.gpuIndex === g.index && p.gpu != null)
            return members.length ? members.reduce((sum, p) => sum + p.gpu, 0) : null
        }
        why = L.Lithic.tr("Per-process GPU engine readings are unavailable.")
        break
    }
    case "energy": {
        const e = s.energy
        limits = e.limits || {}
        const source = e.source === "ac" ? L.Lithic.tr("AC power") : e.source === "battery" ? L.Lithic.tr("Battery") : L.Lithic.tr("Power source unknown")
        const status = e.batteryStatus ? L.Lithic.tr(e.batteryStatus) : e.batteryStatus
        title = [source, status].filter(Boolean).join(" · ")
        plot(L.Lithic.tr("Battery draw"), x => x.energy.batteryPower, watts, 0)
        plot(L.Lithic.tr("Package power"), x => x.energy.packagePower, watts, 0)
        add(L.Lithic.tr("Battery"), percent(e.batteryPercent), "battery")
        add(L.Lithic.tr("Status"), status, "batteryStatus")
        add(L.Lithic.tr("Battery draw"), watts(e.batteryPower), "batteryPower")
        add(L.Lithic.tr("Time remaining"), e.timeToEmptySeconds == null ? "" : F.duration(e.timeToEmptySeconds), "timeToEmpty")
        add(L.Lithic.tr("Battery health"), e.batteryEnergyFull != null && e.batteryEnergyDesign > 0
            ? percent(100 * e.batteryEnergyFull / e.batteryEnergyDesign)
                + " · " + e.batteryEnergyFull.toFixed(1) + " / " + e.batteryEnergyDesign.toFixed(1) + " Wh"
            : "", "batteryHealth")
        add(L.Lithic.tr("Cycles"), e.cycleCount == null ? "" : String(e.cycleCount), "cycleCount")
        add(L.Lithic.tr("Package power"), watts(e.packagePower), "packagePower")
        rank = g => g.energyScore
        format = n => n === 0 ? L.Lithic.tr("Idle") : L.Lithic.tr("%1 impact").arg(n.toFixed(1))
        note = L.Lithic.tr("Energy impact estimates each process group’s CPU, graphics and disk activity.")
        break
    }
    case "thermals": {
        const hot = s.thermal.hotspot
        title = hot ? L.Lithic.tr("Hotspot · %1 · %2").arg(hot.chip).arg(hot.label) : L.Lithic.tr("Thermals")
        if (hot) {
            plot(L.Lithic.tr("Hotspot"), x => (x.thermal.sensors || []).find(t => t.id === hot.id)?.temperature, degrees, 0)
            add(L.Lithic.tr("Maximum"), degrees(hot.max), "thermal." + hot.id + ".max")
            add(L.Lithic.tr("Critical"), degrees(hot.critical), "thermal." + hot.id + ".critical")
        } else note = limits["thermal.hotspot"] || L.Lithic.tr("No hotspot sensor was found.")
        rowTitle = L.Lithic.tr("Temperature sensors")
        for (const sensor of s.thermal.sensors || [])
            rows.push({title: sensor.label + " · " + sensor.chip,
                       detail: L.Lithic.tr("Max %1 · Critical %2").arg(degrees(sensor.max) || "—").arg(degrees(sensor.critical) || "—"),
                       value: degrees(sensor.temperature)})
        why = L.Lithic.tr("Sensors cannot attribute heat to individual processes.")
        break
    }
    }
    const leaders = rank ? (s.groups || []).map(g => ({group: g, value: rank(g)}))
                   .filter(entry => entry.value != null).sort((a, b) => b.value - a.value).slice(0, 5)
                   .map(e => ({group: e.group, value: format(e.value)})) : []
    return {title, fields, graphs, note, rowTitle, rows, leaders, why}
}
