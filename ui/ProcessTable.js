.import "Format.js" as F
.import Lithic as L

// marks a word for Words.qml; it is translated where it is shown
function N(s) { return s }

// One projection for the list, tree and both grouped views. Rows refer to a
// single sample. Only selection identities survive the next sample.
const categories = ["apps", "background", "system"]
// process states and energy bands as the collector spells them
var states = [N("running"), N("sleeping"), N("waiting"), N("zombie"), N("idle"), N("dead"), N("unknown"), N("Suspended")]
var bands = [N("very low"), N("low"), N("moderate"), N("high"), N("very high"), N("none")]
var columns = [
    ["status", N("Status"), 86], ["cpu", "CPU", 74], ["memory", N("Memory"), 94],
    ["disk", N("Disk"), 94], ["gpu", "GPU", 72], ["energy", N("Energy"), 94],
    ["pid", "PID", 76], ["threads", N("Threads"), 86], ["user", N("User"), 116],
    ["nice", N("Nice"), 64], ["started", N("Started"), 150], ["unit", N("Unit"), 182],
    ["connections", N("Connections"), 124], ["swap", N("Swap"), 92], ["read", N("Read/s"), 94],
    ["write", N("Write/s"), 94], ["command", N("Command"), 300]
].map(c => ({key: c[0], label: c[1], width: c[2]}))

function leader(group) {
    return group.members.find(m => m.pid === group.leaderPid) || group.members[0]
}

function identity(group, member) {
    return member ? "p:" + member.pid + ":" + member.startTime : "g:" + group.key
}

function value(entry, key) {
    const item = entry.member || entry.group
    switch (key) {
    case "status": return entry.lead.state
    case "pid": return entry.lead.pid
    case "user": case "nice": case "command": return entry.lead[key]
    case "started": return entry.lead.startedAt || null
    case "energy": return item.energyScore
    case "read": return item.diskRead
    case "write": return item.diskWrite
    case "disk": return item.diskRead == null && item.diskWrite == null ? null
        : (item.diskRead || 0) + (item.diskWrite || 0)
    case "swap":
        if (entry.member) return item.swap
        return item.members.reduce((sum, m) => m.swap == null ? sum : (sum || 0) + m.swap, null)
    default: return item[key]
    }
}

function format(entry, key) {
    const v = value(entry, key)
    if (v == null || v === "") return "—"
    switch (key) {
    case "cpu": case "gpu": return F.percent(v)
    case "memory": case "swap": return F.bytes(v)
    case "disk": case "read": case "write": return F.rate(v)
    case "started": return Qt.formatDateTime(new Date(v * 1000), "MMM d hh:mm")
    case "energy": return L.Lithic.tr((entry.member || entry.group).energy.replace("-", " "))
    case "status": return L.Lithic.tr(v === "stopped" ? "Suspended" : v)
    default: return String(v)
    }
}

function total(sample, key) {
    if (!sample) return null
    switch (key) {
    case "cpu": return sample.cpu.usage
    case "memory": return sample.memory.total ? 100 * sample.memory.used / sample.memory.total : null
    case "disk": return sample.disks.reduce((peak, d) => Math.max(peak, d.activePercent), 0)
    case "gpu": return sample.gpus.reduce((peak, g) => g.usage == null ? peak : Math.max(peak, g.usage), null)
    default: return null
    }
}

function heat(entry, key, totalMemory) {
    const v = value(entry, key) || 0
    switch (key) {
    case "cpu": case "gpu": return Math.min(1, v / 100)
    case "memory": return Math.min(1, v / Math.max(totalMemory, 1))
    case "disk": return Math.min(1, Math.log(1 + v / 1048576) / Math.log(51))
    case "energy": return ({"very-low": 0.1, low: 0.25, moderate: 0.5, high: 0.75,
                            "very-high": 1})[(entry.member || entry.group).energy] || 0
    default: return 0
    }
}

function subtitle(entry) {
    if (entry.member) return entry.member.windows?.[0]?.title || entry.member.command || "PID " + entry.member.pid
    const g = entry.group
    const parts = g.subtitle ? [g.subtitle] : []
    if (/\.(service|scope)$/i.test(g.name) && !g.subtitle.includes(g.name)) parts.push(g.name)
    if (g.instances > 1) parts.push(L.Lithic.tr("%1 instances").arg(g.instances))
    const zombies = g.members.filter(m => m.state === "zombie").length
    if (zombies) parts.push((zombies === 1 ? L.Lithic.tr("%1 zombie") : L.Lithic.tr("%1 zombies")).arg(zombies))
    return parts.join(" · ")
}

function matches(item, query) {
    return [item.name, item.subtitle, item.unit, item.command, item.pid, item.user]
        .join(" ").toLowerCase().includes(query)
        || !!item.windows?.some(w => w.title.toLowerCase().includes(query))
}

function makeRow(group, member, sortKey) {
    const row = {group, member, id: identity(group, member), lead: member || leader(group), depth: 0}
    row.order = value(row, sortKey)
    return row
}

function members(groups, tree, query, key, compare) {
    const all = []
    for (const group of groups)
        for (const m of group.members) all.push(makeRow(group, m, key))
    const hits = query ? all.filter(r => matches(r.member, query)) : all
    if (!tree) return hits.sort(compare)

    // Include ancestors across units. The snapshot can span re-parenting or
    // PID reuse, so don't assume a rooted, acyclic tree, or use recursion.
    const byPid = new Map()
    for (const row of all) byPid.set(row.member.pid, row)
    const included = new Set()
    for (let row of hits) {
        while (row && !included.has(row)) {
            included.add(row)
            row = byPid.get(row.member.parentPid)
        }
    }
    const roots = []
    for (const row of included) {
        const parent = byPid.get(row.member.parentPid)
        if (!parent) roots.push(row)
        else {
            if (!parent.children) parent.children = []
            parent.children.push(row)
        }
    }
    const result = []
    const stack = roots.sort(compare).reverse()
    while (included.size) {
        const row = stack.pop() || included.values().next().value
        if (!included.delete(row)) continue
        result.push(row)
        if (row.children) {
            for (const child of row.children.sort(compare).reverse()) {
                if (included.has(child)) {
                    child.depth = row.depth + 1
                    stack.push(child)
                }
            }
            delete row.children
        }
    }
    return result
}

function project(groups, view, query, key, descending, expanded, collapsed) {
    function compare(a, b) {
        const x = a.order ?? -1, y = b.order ?? -1
        const result = typeof x === "number" && typeof y === "number"
            ? x - y : String(x).toLowerCase().localeCompare(String(y).toLowerCase())
        return (descending ? -result : result) || a.lead.pid - b.lead.pid
    }
    if (view >= 2) {
        const rows = members(groups, view === 3, query, key, compare)
        return {rows, count: rows.length}
    }
    const matched = []
    for (const group of groups) {
        const ownMatch = !query || matches(group, query)
        const memberMatch = query && group.members.some(m => matches(m, query))
        if (!ownMatch && !memberMatch) continue
        const row = makeRow(group, null, key)
        row.expanded = !!memberMatch || expanded.includes(group.key)
        row.memberQuery = ownMatch ? "" : query
        matched.push(row)
    }
    matched.sort(compare)
    const rows = []
    function add(items) {
        for (const row of items) {
            rows.push(row)
            if (row.expanded) {
                for (const child of members([row.group], true, row.memberQuery, key, compare)) {
                    child.depth++
                    rows.push(child)
                }
            }
        }
    }
    if (view === 1) add(matched)
    else for (const section of categories) {
        const items = matched.filter(r => r.group.category === section)
        if (!items.length) continue
        const open = !!query || !collapsed.includes(section)
        rows.push({id: "s:" + section, section, count: items.length, expanded: open})
        if (open) add(items)
    }
    return {rows, count: matched.length}
}

// Rows keep the places they had when the pointer came over the list: the list sorts again every
// sample, and a process moving under the pointer took the click meant for another. A row seen
// before keeps its place; a new one follows the row it comes after.
function holdOrder(rows, ids) {
    const place = new Map(ids.map((id, i) => [id, i]))
    let last = -1
    const keyed = rows.map((row, i) => {
        const known = place.get(row.id)
        if (known !== undefined) last = known
        return {row, i, key: known !== undefined ? known : last + 0.5}
    })
    keyed.sort((a, b) => a.key - b.key || a.i - b.i)
    return keyed.map(k => k.row)
}
