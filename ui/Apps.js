.pragma library
.import Lithic as L

// marks a word for Words.qml; it is translated where it is shown
function N(s) { return s }

// The names Ryostore uses for the same places.
var sources = {
    Ryoku: "Ryoku", pacman: N("Your system (pacman)"), dnf: N("Your system (dnf)"), xbps: N("Your system (xbps)"),
    aur: N("The AUR"), flatpak: "Flathub", nix: "Nixpkgs", brew: "Homebrew", am: N("AppImages (am)"),
    npm: "npm", pnpm: "npm (pnpm)", bun: "npm (bun)", pip: "PyPI (pip)", pipx: "PyPI (pipx)", uv: "PyPI (uv)",
    cargo: "crates.io (cargo)", go: N("Go modules"), gem: "RubyGems (gem)", composer: "Packagist (composer)",
    mise: "mise", local: N("Installed by hand"), Local: N("Installed by hand")
}
function sourceName(key) { return L.Lithic.tr(sources[key] || key) }

// In the order they are listed. Parts of the system wait behind their own filter.
var kinds = [
    {id: "ryoku", label: N("Made for Ryoku")},
    {id: "app", label: N("Apps")},
    {id: "tool", label: N("Tools and packages")},
    {id: "system", label: N("Parts of the system")}
]
function kindOf(app) { return app.kind || "app" }

function filters(apps) {
    const count = keep => apps.filter(keep).length
    const all = [{id: "", label: L.Lithic.tr("Everything"), count: count(app => kindOf(app) !== "system")}]
        .concat(kinds.map(kind => ({id: kind.id, label: L.Lithic.tr(kind.label), count: count(app => kindOf(app) === kind.id)})))
        .concat([{id: "updates", label: L.Lithic.tr("Ryoku updates"), count: count(app => app.update)}])
    return all.filter(option => !option.id || option.count)
}

function places(apps) {
    const counts = new Map()
    for (const app of apps) counts.set(app.source, (counts.get(app.source) || 0) + 1)
    return [{id: "", label: L.Lithic.tr("Anywhere"), count: apps.length}].concat(Array.from(counts, ([id, count]) =>
        ({id, label: sourceName(id), count})).sort((a, b) => b.count - a.count || a.label.localeCompare(b.label)))
}

function plain(text) { return (text || "").toLowerCase().replace(/[-_.\/\s]+/g, " ").trim() }

// How well an app answers a search: 0 is its name, -1 is no match.
function rank(app, query) {
    const wanted = plain(query)
    if (!wanted) return 0
    const names = [plain(app.name), plain(app.package)]
    if (names.includes(wanted)) return 0
    // Parts of the system come after everything that can be removed.
    const behind = kindOf(app) === "system" ? 10 : 0
    if (names.some(name => name.startsWith(wanted))) return 1 + behind
    if (names.some(name => name.includes(" " + wanted))) return 2 + behind
    const joined = wanted.replace(/ /g, "")
    if (names.some(name => name.replace(/ /g, "").includes(joined))) return 3 + behind
    const text = " " + names.concat(plain(app.summary), plain(app.source), plain(sourceName(app.source)).replace(/[()]/g, "")).join(" ")
    return wanted.split(" ").every(word => text.includes(" " + word)) ? 4 + behind : -1
}

// One letter missing, added, wrong or swapped with the next.
function nearly(app, query) {
    const wanted = plain(query)
    return wanted.length > 3 && [plain(app.name), plain(app.package)].some(name => [name].concat(name.split(" ")).some(word => {
        let i = 0
        while (i < wanted.length && wanted[i] === word[i]) ++i
        const a = wanted.slice(i), b = word.slice(i)
        return a.slice(1) === b.slice(1) || a === b.slice(1) || a.slice(1) === b
            || a.slice(2) === b.slice(2) && a[0] === b[1] && a[1] === b[0]
    }))
}

// Everything a search finds, before the filters. A likely typo counts only when nothing else does.
function matches(apps, query) {
    const found = apps.map(app => ({app, rank: rank(app, query)})).filter(row => row.rank >= 0)
    return found.length || !plain(query) ? found : apps.filter(app => nearly(app, query)).map(app => ({app, rank: 0}))
}

function shown(app, view) {
    if (view.source && app.source !== view.source) return false
    if (view.kind === "updates") return !!app.update
    if (view.kind) return kindOf(app) === view.kind
    return kindOf(app) !== "system" || !!plain(view.query)
}

var mib = 1024 * 1024
var sizes = [
    {label: N("1 GiB or more"), from: 1024 * mib}, {label: N("100 MiB to 1 GiB"), from: 100 * mib},
    {label: N("10 to 100 MiB"), from: 10 * mib}, {label: N("Under 10 MiB"), from: 1}, {label: N("Size unknown"), from: 0}
]

// view: query, kind, source, byName, bySize. size(app) is what it takes up in all.
function groups(found, view, size) {
    const searching = !!plain(view.query)
    const titles = view.bySize ? sizes.map(step => step.label) : searching || view.kind ? [""] : kinds.map(kind => kind.label)
    const lists = titles.map(() => [])
    for (const row of found) {
        if (!shown(row.app, view)) continue
        const bytes = size(row.app)
        const at = view.bySize ? sizes.findIndex(step => bytes >= step.from)
            : titles.length === 1 ? 0 : kinds.findIndex(kind => kind.id === kindOf(row.app))
        lists[at].push({app: row.app, rank: row.rank, size: bytes})
    }
    return titles.map((title, i) => ({title: L.Lithic.tr(title), rows: lists[i].sort((a, b) =>
        a.rank - b.rank || (view.byName ? 0 : b.size - a.size) || a.app.name.localeCompare(b.app.name))}))
        .filter(group => group.rows.length)
}

var shared = ["Ryoku", "pacman", "aur", "dnf", "xbps"]

// What the question before a removal says. files are the ones deleted for an app
// that no package manager installed.
function warning(app, files) {
    if (files.length) {
        const more = files.length - 6
        return L.Lithic.tr("No package manager installed %1, so RyoManager deletes these itself:").arg(app.name) + "\n"
            + files.slice(0, 6).join("\n") + (more > 0 ? "\n" + L.Lithic.tr("and %1 more").arg(more) : "")
    }
    return (shared.includes(app.source)
        ? L.Lithic.tr("This uninstalls %1 for everyone on this computer and can ask for your password.").arg(app.name)
        : L.Lithic.tr("This uninstalls %1, which came from %2.").arg(app.name).arg(sourceName(app.source)))
        + " " + L.Lithic.tr("Your settings and files stay.")
}
