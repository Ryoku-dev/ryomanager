import QtQuick
import QtTest
import Lithic
import "../ui" as Manager
import "../ui/Pages.js" as Pages

TestCase {
    id: testCase
    name: "HubNavigation"
    when: windowShown
    property string initialPage: "system"

    // A local UI bridge. No test should contact the desktop or change a real setting.
    QtObject {
        id: nativeBridge
        readonly property bool showGloss: true
        property bool deferred: false
        property int request: 0
        property int changeRequest: 0
        property var actions: []
        property var diskRequest: null
        property bool fullVolume: false
        property var usage: []
        property var rescanned: null
        property bool deferUsage: false
        property var needs: []
        property int usageRequest: -1
        readonly property double gib: 1024 * 1024 * 1024
        signal response(int id, string data, string problem)
        signal backendEvent(string name, string data)
        signal navigate(string page)
        signal appearanceChanged()
        function call(id, method, args) {
            if (method === "Disks") {
                const volume = {id:"partition", uuid:"test-uuid", device:"image1", kind:"volume", label:"Test",
                                offset:1048576, size:120*gib, min:50*gib, max:150*gib, used:35*gib, available:85*gib,
                                fs:"ext4", mounts:["/mnt/example"], offline:true}
                const free = {kind:"free", offset:volume.offset+volume.size, size:30*gib}
                const disk = {id:"test-drive", table:"gpt", bus:"image", device:"image", size:151*gib,
                              regions:[volume, free]}
                if (fullVolume) {
                    Object.assign(volume, {fs:"btrfs", mounts:["/"], system:true, offline:false, min:volume.size,
                        max:volume.size, used:110*gib, available:10*gib, shrinkReserve:11*gib})
                    disk.size = volume.offset + volume.size
                    disk.regions = [volume]
                }
                response(id, JSON.stringify({disks:[disk], filesystems:["ext4"], letters:["E"]}), "")
            }
            if (method === "ChangeDisk") diskRequest = JSON.parse(args)[0]
            if (method === "Applications" && deferred) {
                request = id
                return
            }
            if (method === "RescanApplications") {
                if (rescanned) response(id, JSON.stringify(rescanned), "")
                return
            }
            if (method === "AppNeeds") response(id, JSON.stringify({needs, files:[]}), "")
            if (method === "ChangeApp") changeRequest = id
            if (method === "ChangeApp" || method === "ClearAppCache") actions = actions.concat([[method, ...JSON.parse(args)]])
            if (method === "Applications") {
                const apps = ["Browser", "Editor"].map(name => ({
                    key: name, name, package: name, source: "local", bytes: 1024, builtin: false, canRemove:false
                }))
                response(id, JSON.stringify({apps, count:2, total:2048}), "")
            }
            if (method === "AppData" && deferUsage) usageRequest = id
            else if (method === "AppData") response(id, JSON.stringify(usage), "")
            if (method === "Version") response(id, '"0.6.2"', "")
            if (method === "Plate") response(id, '""', "")
        }
    }
    Component { id: app; Manager.Main { width: 1100; height: 680 } }
    function init() {
        nativeBridge.fullVolume = false
        nativeBridge.diskRequest = null
        nativeBridge.usage = []
        nativeBridge.rescanned = null
        nativeBridge.actions = []
        nativeBridge.deferUsage = false
        nativeBridge.needs = []
    }
    function test_drawerAndSections() {
        const window = createTemporaryObject(app, testCase)
        verify(window)
        const sidebar = findChild(window.contentItem, "sidebar")
        verify(sidebar)
        verify(sidebar.visible)
        compare(window.outline[0].name, "Live usage")
        window.chooseSection(1)
        compare(window.outlineIndex, 1)
        nativeBridge.navigate("storage/folders")
        compare(window.outlineIndex, 1)
        window.chooseSection(0)
        compare(window.subpage, "drives")
        compare(window.outlineIndex, 0)
        sidebar.search.text = "installed"
        sidebar.search.accepted()
        compare(window.page.key, "apps")
        // the address Ryoku Settings opens
        nativeBridge.navigate("system")
        nativeBridge.navigate("storage/apps")
        compare(window.page.key, "apps")
        // Hub keeps the tree at the normal half-screen width on a tiled desktop.
        window.width = 949
        verify(sidebar.visible)
        window.width = 880
        verify(sidebar.visible)
        window.width = 879
        tryCompare(sidebar, "visible", false)
        window.width = 680
        tryCompare(sidebar, "visible", false)
        window.focusSearch()
        tryCompare(sidebar, "visible", true)
        sidebar.search.text = "uptime"
        sidebar.search.accepted()
        tryCompare(window, "pageIndex", 0)
        compare(sidebar.search.text, "")
        verify(!sidebar.visible)
        window.close()
    }
    function button(item, text) {
        if (item.text === text && typeof item.clicked === "function") return item
        for (const child of item.children) {
            const result = button(child, text)
            if (result) return result
        }
        return null
    }
    function each(item, visit) {
        visit(item)
        for (const child of item.children) each(child, visit)
    }
    // Material's sidebar badges wear the reader's colours: one circle for every folder, the
    // open line's in the accent, on 52 rows, as Ryoku Settings draws them
    function test_materialBadges() {
        if (Lithic.design !== "material") skip("run with LITHIC_DESIGN=material")
        const window = createTemporaryObject(app, testCase)
        nativeBridge.navigate("about")
        const sidebar = findChild(window.contentItem, "sidebar")
        const lines = () => {
            const found = []
            each(sidebar, row => {
                if (row.holdsSelection === undefined || row.depth !== 0 || !row.visible) return
                each(row, badge => {
                    if (badge.fill === undefined || !badge.visible) return
                    each(badge, glyph => {
                        if (glyph.name === row.glyph && glyph.ink !== undefined) found.push({row, badge, glyph})
                    })
                })
            })
            return found
        }
        tryVerify(() => lines().length === Pages.folders.length + 1)
        for (const {row, badge, glyph} of lines()) {
            const on = row.selected || row.holdsSelection
            compare(row.implicitHeight, 54, row.text)
            compare(badge.width, 36, row.text)
            compare(badge.cut, 18, row.text + " is a circle")
            compare(glyph.size, 20, row.text)
            tryVerify(() => Qt.colorEqual(badge.fill, on ? Lithic.sel : Lithic.container), 1000, row.text + " fill " + badge.fill)
            verify(Qt.colorEqual(glyph.ink, on ? Lithic.onSel : Lithic.containerInk), row.text + " ink")
        }
        compare(lines().filter(line => line.row.selected).length, 1)
        window.close()
    }

    function test_confirmationAndPrompt() {
        const window = createTemporaryObject(app, testCase)
        window.requestActivate()
        let calls = 0
        const dialog = findChild(window, "confirmation")
        verify(dialog)
        window.confirm("End process?", "Test action", () => ++calls)
        tryCompare(dialog, "opened", true)
        compare(dialog.title, "End process?")
        compare(calls, 0)
        mouseClick(button(dialog.contentItem, "Cancel"))
        tryCompare(dialog, "visible", false)
        compare(calls, 0)
        window.confirm("Remove Browser?", "Only a fixture", () => ++calls)
        tryCompare(dialog, "opened", true)
        mouseClick(button(dialog.contentItem, "Confirm"))
        tryCompare(dialog, "visible", false)
        compare(calls, 1)
        let saved = ""
        window.prompt("Rename", "Enter a name", "New name", value => saved = value)
        tryCompare(dialog, "opened", true)
        mouseClick(button(dialog.contentItem, "Save"))
        tryCompare(dialog, "visible", false)
        compare(saved, "New name")
        window.close()
    }

    function test_delayedInventoryAndRemove() {
        const window = createTemporaryObject(app, testCase, {width:1908, height:1155})
        window.requestActivate()
        nativeBridge.deferred = true
        nativeBridge.navigate("storage/apps")
        nativeBridge.deferred = false
        const list = window.scrollView
        verify(list)
        wait(50)
        const apps = []
        for (let i = 0; i < 67; ++i)
            apps.push({key:"pacman:test" + i, package:"test" + i, name:"Test " + i,
                       source:"pacman", bytes:104857600 - i, canRemove:true, builtin:false})
        nativeBridge.response(nativeBridge.request, JSON.stringify({apps, count:apps.length, total:7025456989}), "")
        tryVerify(() => list.count > 0 && list.itemAtIndex(0) !== null)
        wait(100)
        tryVerify(() => Math.abs(list.headerItem.mapToItem(list, 0, 0).y) <= 1)
        const refresh = button(list.headerItem, "Refresh")
        verify(refresh && refresh.mapToItem(list, 0, 0).y >= 0)
        const remove = button(list.itemAtIndex(0), "Remove")
        verify(remove && remove.enabled)
        mouseClick(remove)
        const dialog = findChild(window, "confirmation")
        tryCompare(dialog, "opened", true)
        compare(dialog.title, "Remove Test 0?")
        compare(nativeBridge.actions.length, 0)
        mouseClick(button(dialog.contentItem, "Confirm"))
        tryCompare(dialog, "visible", false)
        compare(nativeBridge.actions, [["ChangeApp", "pacman:test0", "remove"]])
        nativeBridge.response(nativeBridge.changeRequest, "null", "")
        // gone at once: the new scan that follows takes seconds
        tryVerify(() => list.itemAtIndex(0) && list.itemAtIndex(0).modelData.items[0].app.name === "Test 1")
        compare(list.apps.length, 66)
        // what other packages need says so in its row and asks nothing
        nativeBridge.needs = ["test2"]
        list.askRemove(list.apps[0])
        verify(!dialog.opened)
        compare(list.blockedReason, "test2 needs Test 1. Remove it first.")
        window.close()
    }

    function test_cacheAndCatalogueActions_data() {
        return [
            {tag:"cache", button:"Clear cache", expected:["ClearAppCache", "ryoku:optional"]},
            {tag:"remove", button:"Remove", expected:["ChangeApp", "ryoku:optional", "remove"]}
        ]
    }
    function test_cacheAndCatalogueActions(data) {
        const window = createTemporaryObject(app, testCase, {width:1380, height:860})
        window.requestActivate()
        nativeBridge.deferred = true
        nativeBridge.navigate("storage/apps")
        nativeBridge.deferred = false
        const apps = [{key:"ryoku:optional", name:"Optional", package:"optional", source:"Ryoku",
                       bytes:104857600, canRemove:true, builtin:false}]
        nativeBridge.usage = [{key:apps[0].key, cache:1048576, data:0}]
        nativeBridge.response(nativeBridge.request, JSON.stringify({apps, count:1, total:apps[0].bytes}), "")
        const list = window.scrollView
        tryVerify(() => list.itemAtIndex(0) !== null)
        const action = button(list.itemAtIndex(0), data.button)
        tryVerify(() => action.visible && action.enabled && action.height > 0)
        wait(100)
        mouseClick(action)
        const dialog = findChild(window, "confirmation")
        tryCompare(dialog, "opened", true)
        compare(nativeBridge.actions.length, 0)
        mouseClick(button(dialog.contentItem, "Confirm"))
        tryCompare(dialog, "visible", false)
        compare(nativeBridge.actions, [data.expected])
        window.close()
    }

    // sizes that arrive while the pointer is over Installed apps show at once, but the rows keep
    // their places until the pointer leaves, so a Remove button stays with its app
    function test_installedAppsHoldTheirPlaceWhenSizesArrive() {
        const window = createTemporaryObject(app, testCase, {width:1380, height:860})
        tryCompare(window.contentItem, "width", 1380)
        nativeBridge.deferred = true
        nativeBridge.deferUsage = true
        nativeBridge.navigate("storage/apps")
        nativeBridge.deferred = false
        const mib = 1048576
        const apps = ["Big", "Small"].map((name, i) => ({key:"pacman:" + name, package:name, name, source:"pacman",
                                                          bytes:(200 - 50 * i) * mib, canRemove:true, builtin:false}))
        nativeBridge.response(nativeBridge.request, JSON.stringify({apps, count:2, total:350 * mib}), "")
        const list = window.scrollView
        tryVerify(() => list.itemAtIndex(0) !== null)
        const first = () => list.itemAtIndex(0).modelData.items[0].app.name
        compare(first(), "Big")
        mouseMove(list.itemAtIndex(0), 40, 40)
        nativeBridge.response(nativeBridge.usageRequest, JSON.stringify([{key:"pacman:Small", cache:0, data:500 * mib}]), "")
        wait(50)
        compare(first(), "Big", "the rows reordered under the pointer")
        mouseMove(window.contentItem, 5, window.height - 5)
        tryVerify(() => first() === "Small", 2000, "the rows regroup once the pointer leaves")
        window.close()
    }

    // gpk's last scan can be days old: the page shows it, then follows with a new one
    function test_newScanReplacesTheLastOne() {
        const mine = name => ({key:"npm:" + name, name, package:name, source:"npm", kind:"tool", bytes:1024, canRemove:true, builtin:false})
        nativeBridge.rescanned = {apps:[mine("prettier")], count:1, total:1024}
        const window = createTemporaryObject(app, testCase)
        nativeBridge.navigate("apps")
        compare(window.scrollView.apps.map(app => app.name), ["prettier"])
        verify(!window.scrollView.busy)
        window.close()
    }

    function test_filterKeepsFocus() {
        const window = createTemporaryObject(app, testCase)
        window.requestActivate()
        tryCompare(window, "active", true)
        nativeBridge.navigate("storage/apps")
        const field = findChild(window.contentItem, "appFilter")
        verify(field)
        field.forceActiveFocus()
        tryCompare(field, "activeFocus", true)
        field.text = "E"
        wait(25)
        verify(field.activeFocus)
        field.text = "Edit"
        wait(25)
        verify(field.activeFocus)
        window.close()
    }
    // closing the Columns menu by pressing elsewhere used to press what lay under it too
    function test_columnsMenuTakesTheOutsidePress() {
        const window = createTemporaryObject(app, testCase)
        tryCompare(window.contentItem, "width", window.width)
        nativeBridge.navigate("processes")
        const columns = button(window.contentItem, "Columns")
        verify(columns)
        mouseClick(columns)
        const picker = Array.from(columns.resources).find(o => o.objectName === "columnPicker")
        verify(picker)
        tryCompare(picker, "opened", true)
        let overview = null
        each(findChild(window.contentItem, "sidebar"), item => { if (!overview && item.text === "Overview" && item.clicked) overview = item })
        verify(overview, "the sidebar's Overview row")
        mouseClick(overview)
        tryCompare(picker, "visible", false)
        compare(window.page.key, "processes", "the press that closed the menu also opened Overview")
        mouseClick(overview)
        tryCompare(window.page, "key", "system")
        window.close()
    }
    // selecting a group keeps the table still: no column moves, and a second click on the row
    // does not open the group under the pointer (only its chevron does)
    function test_selectingAGroupKeepsTheTableStill() {
        const window = createTemporaryObject(app, testCase, {width: 1500})
        tryCompare(window.contentItem, "width", 1500)
        const member = {pid: 42, parentPid: 1, name: "editor", cpu: 3, startTime: 1, windows: [], energy: "low"}
        window.snapshot = {memory: {total: 1e10}, groups: [{key: "editor", name: "Editor", category: "apps", leaderPid: 42, energy: "low",
                                     windows: [], members: [member, Object.assign({}, member, {pid: 43})]}]}
        nativeBridge.navigate("processes")
        const page = findChild(window.contentItem, "stage").item
        tryVerify(() => page && page.rows.some(r => r.group))
        const order = page.shown.map(c => c.key)
        let row = null
        tryVerify(() => { each(page, item => { if (!row && item.text === "Editor" && item.entry) row = item }); return row }, 3000, "the Editor row")
        mouseClick(row, row.width / 2, row.height / 2)
        tryVerify(() => page.inspecting)
        wait(400) // the inspector opens and the list narrows
        compare(page.shown.map(c => c.key), order, "opening the inspector moved the columns")
        mouseClick(row, row.width / 2, row.height / 2)
        verify(page.inspecting)
        compare(page.rows.filter(r => r.member).length, 0, "a second click on the row opened the group")
        window.close()
    }
    // Connections rows move with the arrow keys like Processes, and open details follow
    function test_connectionsArrowKeys() {
        const window = createTemporaryObject(app, testCase, {width: 1500})
        tryCompare(window.contentItem, "width", 1500)
        nativeBridge.navigate("connections")
        const stage = findChild(window.contentItem, "stage")
        const page = stage.item
        const socket = n => ({protocol: "TCP", local: "127.0.0.1:" + n, remote: "10.0.0.1:" + n, state: "Established",
                              reach: "local network", findings: [], owner: {name: "app" + n, pid: n, startTime: 1}})
        page.sockets = [socket(1), socket(2), socket(3)]
        page.loaded = true
        let first = null
        tryVerify(() => { each(page, item => { if (!first && item.text === "app1" && item.item) first = item }); return first }, 3000, "the first row")
        mouseClick(first)
        compare(page.selected, page.key(page.sockets[0]))
        keyClick(Qt.Key_Down)
        compare(page.selected, page.key(page.sockets[1]))
        keyClick(Qt.Key_End)
        compare(page.selected, page.key(page.sockets[2]))
        keyClick(Qt.Key_Home)
        compare(page.selected, page.key(page.sockets[0]))

        // a long blocked list scrolls; its rows stop short of the scroll rail's grab area
        page.blocked = Array.from({length: 30}, (_, n) => "10.0.0." + n)
        let blockedRow = null
        tryVerify(() => { each(page, item => { if (!blockedRow && item.title === "10.0.0.0") blockedRow = item }); return blockedRow }, 3000)
        const blockedList = blockedRow.ListView.view
        tryVerify(() => blockedList.railWidth > 0, 3000, "the blocked list overflows")
        verify(blockedRow.width + blockedList.railWidth <= blockedList.width, "a blocked row runs under the scroll rail")
        window.close()
    }
    // system services say they are read only even in the narrowest window
    function test_systemServicesSayReadOnlyWhenNarrow() {
        const window = createTemporaryObject(app, testCase, {width: 680, height: 540})
        tryCompare(window.contentItem, "width", 680)
        nativeBridge.navigate("services")
        const page = findChild(window.contentItem, "stage").item
        page.scope = "system"
        let label = null
        tryVerify(() => { each(page, item => { if (!label && item.text === "System services · Read only" && item.visible) label = item }); return label }, 3000)
        window.close()
    }
    // a page arrives in its style's way and always settles whole, whatever the style
    function test_pageArrivalSettles() {
        const window = createTemporaryObject(app, testCase)
        const stage = findChild(window.contentItem, "stage")
        for (const page of ["processes", "history", "power"]) {
            nativeBridge.navigate(page)
            tryCompare(stage, "opacity", 1, 2000)
            tryCompare(stage, "scale", 1)
            tryCompare(stage.transform[0], "y", 0)
        }
        window.close()
    }
    Component {
        id: tip
        Tooltip { text: "Private memory"; delay: 0 }
    }
    function test_processTooltip() {
        const window = createTemporaryObject(app, testCase)
        const anchor = findChild(window.contentItem, "sidebar")
        failOnWarning(/.*Cannot read property 'look'.*/)
        const popup = createTemporaryObject(tip, window.contentItem, {anchorItem: anchor})
        verify(popup)
        popup.open()
        tryCompare(popup, "opened", true)
        popup.close()
        window.close()
    }
    function test_resizeEditor_data() {
        return [{tag:"shrink", full:false}, {tag:"reserve", full:true}]
    }
    function test_resizeEditor(data) {
        nativeBridge.fullVolume = data.full
        const window = createTemporaryObject(app, testCase, {width:1380, height:860})
        window.requestActivate()
        tryCompare(window, "active", true)
        nativeBridge.navigate("storage/drives")
        const list = window.scrollView
        verify(list)
        wait(100)
        const options = button(list, "Drive and volume options")
        verify(options)
        mouseClick(options)
        const resize = button(list, "Resize")
        tryCompare(resize, "enabled", true)
        wait(400)
        mouseClick(resize)
        const editor = findChild(window, "volumeEditor")
        verify(editor)
        tryCompare(editor, "opened", true)
        const size = findChild(editor, "volumeSize")
        verify(size)
        if (data.full) {
            verify(!editor.ready && !size.visible)
            verify(editor.blocked.includes("11.0 GiB"))
            verify(editor.blocked.includes("unallocated space"))
            compare(button(editor.contentItem, "Resize"), null)
            mouseClick(button(editor.contentItem, "Find large files"))
            tryCompare(window, "subpage", "folders")
            compare(nativeBridge.diskRequest, null)
            window.close()
            return
        }
        const submit = button(editor.contentItem, "Resize")
        verify(submit)
        verify(!submit.enabled)
        size.forceActiveFocus()
        size.selectAll()
        keyClick(Qt.Key_8)
        keyClick(Qt.Key_0)
        compare(size.text, "80")
        compare(editor.target, 80 * nativeBridge.gib)
        verify(editor.ready)
        tryVerify(() => button(editor.contentItem, "Resize")?.enabled === true)
        compare(nativeBridge.diskRequest, null)
        mouseClick(button(editor.contentItem, "Resize"))
        tryVerify(() => nativeBridge.diskRequest !== null)
        compare(nativeBridge.diskRequest.action, "resize")
        compare(nativeBridge.diskRequest.disk, "test-drive")
        compare(nativeBridge.diskRequest.id, "partition")
        compare(nativeBridge.diskRequest.target, 80 * nativeBridge.gib)
        window.close()
    }

    // Material draws the drive map's tiles as pills. Their name, check and bar start at the
    // top padding and must stay 8 clear of the end's curve there.
    function test_driveMapClearsCurve() {
        const window = createTemporaryObject(app, testCase, {width:1100, height:760})
        nativeBridge.navigate("storage/drives")
        const tiles = []
        const collect = item => {
            if ("region" in item && "controlCut" in item) tiles.push(item)
            for (const child of item.children) collect(child)
        }
        tryVerify(() => { tiles.length = 0; collect(window.contentItem); return tiles.length === 2 })
        for (const tile of tiles) {
            const r = tile.controlCut, t = tile.topPadding
            const bend = t < r ? r - Math.sqrt(r * r - (r - t) * (r - t)) : 0
            verify(tile.leftPadding - bend >= 8, tile.accessibleName + ": " + (tile.leftPadding - bend))
            verify(tile.rightPadding - bend >= 8, tile.accessibleName + ": " + (tile.rightPadding - bend))
        }
        window.close()
    }

    function test_resourceSearch() {
        const devices = [{key:"memory", name:"Memory"}, {key:"disk:sda", name:"sda"}]
        compare(Pages.search("memory", devices)[0].key, "performance/memory")
        compare(Pages.search("sda", devices)[0].key, "performance/disk:sda")
        compare(Pages.search("apps", devices)[0].key, "apps")
    }
    function test_foldersAndShortcuts() {
        const keys = Pages.folders.reduce((all, group) => all.concat(group.pages), []).sort((a,b) => a-b)
        compare(keys.map(i => Pages.pages[i].key), ["system", "performance", "processes", "history",
                                                    "connections", "files", "services", "startup", "storage", "power", "apps"])
        compare(Pages.pages[10].key, "about")
    }
}
