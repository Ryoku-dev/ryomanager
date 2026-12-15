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
        signal response(int id, string data, string problem)
        signal backendEvent(string name, string data)
        signal navigate(string page)
        signal appearanceChanged()
        function call(id, method, args) {
            if (method === "Applications") {
                const apps = ["Browser", "Editor"].map(name => ({
                    key: name, name, package: name, source: "local", bytes: 1024, builtin: false, canRemove:false
                }))
                response(id, JSON.stringify({apps, count:2, total:2048}), "")
            }
            if (method === "AppData") response(id, "[]", "")
            if (method === "Version") response(id, '"0.6.2"', "")
            if (method === "Plate") response(id, '""', "")
        }
    }
    Component { id: app; Manager.Main { width: 1100; height: 680 } }
    function test_drawerAndSections() {
        const window = createTemporaryObject(app, testCase)
        verify(window)
        const sidebar = findChild(window.contentItem, "sidebar")
        verify(sidebar)
        verify(sidebar.visible)
        compare(window.outline[0].name, "Live usage")
        window.chooseSection(1)
        compare(window.outlineIndex, 1)
        nativeBridge.navigate("storage/apps")
        compare(window.outlineIndex, 2)
        window.chooseSection(0)
        compare(window.subpage, "drives")
        compare(window.outlineIndex, 0)
        sidebar.search.text = "installed"
        sidebar.search.accepted()
        compare(window.subpage, "apps")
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
    function test_resourceSearch() {
        const devices = [{key:"memory", name:"Memory"}, {key:"disk:sda", name:"sda"}]
        compare(Pages.search("memory", devices)[0].key, "performance/memory")
        compare(Pages.search("sda", devices)[0].key, "performance/disk:sda")
        compare(Pages.search("apps", devices)[0].key, "storage/apps")
    }
    function test_foldersAndShortcuts() {
        const keys = Pages.folders.reduce((all, group) => all.concat(group.pages), []).sort((a,b) => a-b)
        compare(keys.map(i => Pages.pages[i].key), ["system", "performance", "processes", "history",
                                                    "connections", "files", "services", "startup", "storage", "power"])
        compare(Pages.pages[10].key, "about")
    }
}
