.pragma library

// Keep this order stable for the existing Alt+digit shortcuts and --page links.
var pages = [
    {key:"system", name:"Overview", gloss:"概要", glyph:"computer", view:"OverviewPage", terms:"hardware kernel uptime"},
    {key:"performance", name:"Performance", gloss:"性能", glyph:"monitoring", view:"PerformancePage", terms:"cpu memory graphics gpu disk network energy temperature sensors"},
    {key:"processes", name:"Processes", gloss:"処理", glyph:"account_tree", view:"ProcessesPage", terms:"task tree priority suspend resume stop end"},
    {key:"history", name:"History", gloss:"履歴", glyph:"history", view:"HistoryPage", terms:"events record activity journal"},
    {key:"connections", name:"Connections", gloss:"接続", glyph:"lan", view:"ConnectionsPage", terms:"tcp udp ports listening firewall block"},
    {key:"files", name:"Open files", gloss:"使用中", glyph:"folder_open", view:"FilesPage", terms:"owner handles folder lock"},
    {key:"services", name:"Services", gloss:"常駐", glyph:"settings", view:"ServicesPage", terms:"units running failed"},
    {key:"startup", name:"Startup", gloss:"起動", glyph:"rocket_launch", view:"StartupPage", terms:"login sign-in autostart launch environment variables"},
    {key:"storage", name:"Storage", gloss:"記憶", glyph:"hard_drive", view:"StoragePage", terms:"drives volumes format partitions scan folders trash apps packages"},
    {key:"power", name:"Power", gloss:"電源", glyph:"bolt", view:"PowerPage", terms:"profile balance battery charge sleep governor"},
    {key:"about", name:"About", gloss:"情報", glyph:"info", view:"AboutPage", terms:"version license updates"}
]

// `hue` is the colour a folder's icon wears in Material, an index of Lithic.tonalHues
var folders = [
    {name:"System", gloss:"系統", glyph:"computer", hue:1, pages:[0, 1, 3]},
    {name:"Activity", gloss:"稼働", glyph:"monitoring", hue:5, pages:[2, 4, 5]},
    {name:"Management", gloss:"管理", glyph:"tune", hue:3, pages:[6, 7, 8, 9]}
]

// the hue of the folder holding a page ("storage/drives" counts as storage); About is grey
function hue(key) {
    const index = pages.findIndex(page => page.key === String(key).split("/")[0])
    const folder = folders.find(f => f.pages.includes(index))
    return folder ? folder.hue : 9
}

var storage = [{key:"drives", name:"Drives"}, {key:"folders", name:"Folders"}, {key:"apps", name:"Installed apps"}]

function pad(n) {
    return String(n).padStart(2, "0")
}

// A section match opens that section directly, even while its page is closed.
function search(query, devices) {
    const matches = []
    const related = []
    for (const page of pages) {
        if ((page.name + " " + page.key).toLowerCase().includes(query)) {
            matches.push(page)
            continue
        }
        const sections = page.key === "storage" ? storage : page.key === "performance" ? devices : []
        const children = sections.filter(s => (s.name + " " + s.key).toLowerCase().includes(query))
        for (const child of children)
            matches.push({key: page.key + "/" + child.key, name: child.name, glyph: page.glyph, parentName: page.name})
        if (!children.length && page.terms.includes(query)) related.push(page)
    }
    return matches.concat(related)
}
