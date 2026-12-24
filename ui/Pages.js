.pragma library
.import Lithic as L

// marks a word for Words.qml; it is translated where it is shown
function N(s) { return s }

// Keep this order stable for the existing Alt+digit shortcuts and --page links.
var pages = [
    {key:"system", name:N("Overview"), gloss:"概要", glyph:"computer", view:"OverviewPage", terms:"hardware kernel uptime"},
    {key:"performance", name:N("Performance"), gloss:"性能", glyph:"monitoring", view:"PerformancePage", terms:"cpu memory graphics gpu disk network energy temperature sensors"},
    {key:"processes", name:N("Processes"), gloss:"処理", glyph:"account_tree", view:"ProcessesPage", terms:"task tree priority suspend resume stop end"},
    {key:"history", name:N("History"), gloss:"履歴", glyph:"history", view:"HistoryPage", terms:"events record activity journal"},
    {key:"connections", name:N("Connections"), gloss:"接続", glyph:"lan", view:"ConnectionsPage", terms:"tcp udp ports listening firewall block"},
    {key:"files", name:N("Open files"), gloss:"使用中", glyph:"folder_open", view:"FilesPage", terms:"owner handles folder lock"},
    {key:"services", name:N("Services"), gloss:"常駐", glyph:"settings", view:"ServicesPage", terms:"units running failed"},
    {key:"startup", name:N("Startup"), gloss:"起動", glyph:"rocket_launch", view:"StartupPage", terms:"login sign-in autostart launch environment variables"},
    {key:"storage", name:N("Storage"), gloss:"記憶", glyph:"hard_drive", view:"StoragePage", terms:"drives volumes format partitions scan folders trash"},
    {key:"power", name:N("Power"), gloss:"電源", glyph:"bolt", view:"PowerPage", terms:"profile balance battery charge sleep governor"},
    {key:"about", name:N("About"), gloss:"情報", glyph:"info", view:"AboutPage", terms:"version license updates"},
    {key:"apps", name:N("Apps & tools"), gloss:"応用", glyph:"apps", view:"AppsPage", terms:"installed uninstall remove delete programs software packages cache gpk pacman aur flatpak flathub nix npm pip pipx uv cargo"}
]

var folders = [
    {name:N("System"), gloss:"系統", glyph:"computer", pages:[0, 1, 3]},
    {name:N("Activity"), gloss:"稼働", glyph:"monitoring", pages:[2, 4, 5]},
    {name:N("Management"), gloss:"管理", glyph:"tune", pages:[11, 6, 7, 8, 9]}
]

var storage = [{key:"drives", name:N("Drives")}, {key:"folders", name:N("Folders")}]

function pad(n) {
    return String(n).padStart(2, "0")
}

// A section match opens that section directly, even while its page is closed.
function search(query, devices) {
    const matches = []
    const related = []
    for (const page of pages) {
        if ((page.name + " " + L.Lithic.tr(page.name) + " " + page.key).toLowerCase().includes(query)) {
            matches.push(page)
            continue
        }
        const sections = page.key === "storage" ? storage : page.key === "performance" ? devices : []
        const children = sections.filter(s => (s.name + " " + L.Lithic.tr(s.name) + " " + s.key).toLowerCase().includes(query))
        for (const child of children)
            matches.push({key: page.key + "/" + child.key, name: child.name, glyph: page.glyph, parentName: page.name})
        if (!children.length && page.terms.includes(query)) related.push(page)
    }
    return matches.concat(related)
}
