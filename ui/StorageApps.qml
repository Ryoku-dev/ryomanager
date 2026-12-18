import QtQuick
import QtQuick.Layouts
import Lithic
import "Format.js" as F

ListView {
    id: root

    property var inventory: null
    property var usage: ({})
    // the sizes the order was built from: while the pointer is over the list the rows show new
    // sizes but keep their places, and they regroup once it leaves
    property var orderUsage: ({})
    onUsageChanged: if (!hold.hovered) orderUsage = usage
    property double cacheBytes: 0
    property double dataBytes: 0
    property string blockedKey: ""
    property string blockedReason: ""
    property string pendingKey: ""
    property bool clearing: false
    property var job: null
    property bool busy: false
    property bool measuring: false
    property int measurement: 0
    property bool changing: false
    property string source: ""
    property string query: ""
    property bool byName: false
    property bool bySize: true
    readonly property var apps: inventory?.apps || []
    readonly property var sources: {
        const counts = new Map()
        for (const app of apps)
            counts.set(app.source, (counts.get(app.source) || 0) + 1)
        const options = [{id: "", label: "All", count: apps.length}]
        for (const key of Array.from(counts.keys()).sort())
            options.push({id: key, label: sourceName(key), count: counts.get(key)})
        options.push({id: "Updates", label: "Updates", count: inventory?.updates || 0})
        return options
    }
    readonly property int filterIndex: Math.max(0, sources.findIndex(option => option.id === source))
    readonly property real columnWidth: Math.max(1, width - 48)

    function sourceName(key) {
        return ({aur: "AUR", flatpak: "Flatpak", pacman: "Pacman", dnf: "DNF", xbps: "XBPS"})[key] || key
    }

    // Each visible group uses the same SettingRow and Slab as Hub. Limit the
    // number of rows a ListView delegate creates on a large system.
    function sections() {
        const mib = 1024 * 1024
        const labels = ["1 GiB or more", "100 MiB to 1 GiB", "10 to 100 MiB", "Under 10 MiB", "Size unknown"]
        const groups = labels.map(() => [])
        const needle = query.trim().toLowerCase()
        for (const app of apps) {
            if (source && !(source === "Updates" ? app.update : source === app.source)) continue
            if (needle && ![app.name, app.package, app.summary].join(" ").toLowerCase().includes(needle)) continue
            const size = total(app, orderUsage)
            const group = !bySize || size >= 1024 * mib ? 0 : size >= 100 * mib ? 1 : size >= 10 * mib ? 2 : size ? 3 : 4
            groups[group].push({app, size})
        }
        const result = []
        const chunk = 16
        groups.forEach((rows, index) => {
            rows.sort((a, b) => (byName ? 0 : b.size - a.size) || a.app.name.localeCompare(b.app.name))
            for (let i = 0; i < rows.length; i += chunk) {
                result.push({title: bySize && i === 0 ? labels[index] : "", count: rows.length,
                    items: rows.slice(i, i + chunk)})
            }
        })
        return result
    }

    function total(app, from = usage) {
        const use = from[app.key]
        return app.bytes + (use?.data || 0) + (use?.cache || 0)
    }

    function failed(error) {
        busy = changing = false
        pendingKey = ""
        manager.notify(error)
    }

    function refresh() {
        if (busy) return
        busy = true
        manager.call("Applications", [], result => {
            inventory = result
            busy = false
            measuring = true
            const sequence = ++measurement
            if (!sources.some(option => option.id === source)) source = ""
            // Browsing and searching are available before measuring home folders finishes.
            manager.call("AppData", [], data => {
                if (sequence !== root.measurement) return
                const byKey = {}
                let sum = 0
                let dataSum = 0
                for (const entry of data || []) {
                    byKey[entry.key] = entry
                    sum += entry.cache
                    dataSum += entry.data
                }
                usage = byKey
                cacheBytes = sum
                dataBytes = dataSum
                measuring = false
            }, error => {
                if (sequence !== root.measurement) return
                measuring = false
                manager.notify(error)
            })
        }, failed)
    }

    function change(app, clear) {
        if (changing || job) return
        clearing = clear
        changing = true
        pendingKey = app.key
        blockedKey = ""
        manager.call(clear ? "ClearAppCache" : "ChangeApp", clear ? [app.key] : [app.key, "remove"], () => {
            changing = false
            pendingKey = ""
            manager.notify(clear ? app.name + " has an empty cache." : app.name + " is removed. Your settings and files stay.")
            refresh()
        }, error => {
            failed(error)
            refresh()
        })
    }

    function askRemove(app) {
        clearing = false
        changing = true
        pendingKey = app.key
        blockedKey = ""
        manager.call("AppNeeds", [app.key], needs => {
            changing = false
            pendingKey = ""
            if (needs?.length) {
                blockedKey = app.key
                blockedReason = needs.join(", ") + (needs.length === 1 ? " needs " : " need ") + app.name + ". Remove the dependent apps first."
                return
            }
            manager.confirm("Remove " + app.name + "?",
                "This uninstalls " + app.name + " for everyone on this computer. Your settings and files stay.",
                () => change(app, false))
        }, failed)
    }

    Component.onCompleted: {
        refresh()
        manager.call("AppJob", [], running => job = running)
    }

    Connections {
        target: manager
        function onEventReceived(name, data) {
            if (name !== "app-job") return
            root.job = data
            // A change started before this page opened has no local completion callback.
            if (!data && !root.changing) root.refresh()
        }
    }

    // Keep cancellation available when the user filters or scrolls away from the job.
    bottomMargin: jobBar.visible ? jobBar.height : 0
    Slab {
        id: jobBar
        parent: root
        visible: !!root.job
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.columnWidth
        fill: Lithic.stone4
        z: 2
        // Consume clicks on the status surface before they reach app actions.
        MouseArea { anchors.fill: parent }
        RowLayout {
            width: parent.width
            spacing: LithicTokens.space.s3
            ColumnLayout {
                Layout.fillWidth: true
                BodyText {
                    text: root.job ? ({"remove": "Removing ", "install": "Installing ", "update": "Updating "}[root.job.verb] || "")
                        + root.job.name + " · " + (root.job.step || "Waiting for the package manager…") : ""
                    typeRole: "detail"
                }
                BladeProgress {
                    Layout.fillWidth: true
                    active: jobBar.visible
                    indeterminate: !root.job?.total
                    value: root.job?.total ? root.job.done / root.job.total : 0
                }
            }
            Plaque {
                kind: "quiet"
                small: true
                glyph: "close"
                text: "Cancel"
                onClicked: manager.call("CancelAppChange", [])
            }
        }
    }

    clip: true
    // recycled delegates keep a stale input area, so the hover plane lit up a
    // row away from the pointer; the inventory is small enough to keep fresh
    reuseItems: false
    boundsBehavior: Flickable.StopAtBounds
    readonly property var groups: sections()
    onGroupsChanged: {
        // ListView gives focus to the first delegate on reset, even when
        // background size measurements arrive in the middle of typing.
        const search = headerItem?.search
        const typing = search?.activeFocus
        // a new model also sent the list back to the top when the sizes arrived or an app went
        const y = contentY
        model = groups
        contentY = y
        if (typing) search.forceActiveFocus()
    }
    spacing: LithicTokens.space.s3
    HoverHandler {
        id: hold
        onHoveredChanged: if (!hovered) root.orderUsage = root.usage
    }
    ScrollRail {
        parent: root
        anchors.right: parent.right
        height: root.height
        flickable: root
    }

    component Reading: Column {
        required property string caption
        required property string value
        spacing: LithicTokens.space.s1
        Label { typeRole: "section"; text: parent.value; numeric: true }
        Label { typeRole: "caption"; text: parent.caption; inkRole: "fg2" }
    }

    header: ColumnLayout {
        id: head
        // The software scene graph can leave cut controls over the page title
        // while ListView repositions the growing header after inventory arrives.
        layer.enabled: true
        x: (root.width - width) / 2
        width: root.columnWidth
        spacing: LithicTokens.space.s3
        readonly property bool narrow: width < 650
        readonly property alias search: find
        // Inline headers grow upward from the first group. Once Qt has laid
        // out the inventory or a new filter, keep the whole header in view.
        onHeightChanged: {
            if (root.atYBeginning || y + height > root.contentY)
                root.positionViewAtBeginning()
        }

        Slab {
            Layout.topMargin: LithicTokens.space.s4
            Layout.fillWidth: true
            visible: !!root.inventory
            RowLayout {
                width: parent.width
                spacing: LithicTokens.space.s3
                GridLayout {
                    Layout.fillWidth: true
                    columns: head.narrow ? 2 : 4
                    columnSpacing: LithicTokens.space.s5
                    rowSpacing: LithicTokens.space.s3
                    Reading { Layout.fillWidth: true; caption: "App files"; value: F.bytes(root.inventory?.total || 0) }
                    Reading { Layout.fillWidth: true; caption: "Installed apps"; value: F.number(root.inventory?.count || 0) }
                    Reading { Layout.fillWidth: true; caption: "Your data"; value: root.measuring ? "…" : F.bytes(root.dataBytes) }
                    Reading { Layout.fillWidth: true; caption: "Cache"; value: root.measuring ? "…" : F.bytes(root.cacheBytes) }
                }
                Plaque {
                    kind: "quiet"
                    small: true
                    text: "Refresh"
                    glyph: "refresh"
                    enabled: !root.busy && !root.measuring && !root.job && !root.changing
                    onClicked: root.refresh()
                }
            }
        }

        RowLayout {
            visible: !root.inventory
            Layout.topMargin: LithicTokens.space.s4
            Working { active: root.busy; visible: active }
            BodyText {
                text: root.busy ? "Looking for installed apps…" : "Could not read installed apps."
                muted: true
            }
            Plaque { visible: !root.busy; kind: "tonal"; glyph: "refresh"; text: "Retry"; onClicked: root.refresh() }
        }
        BodyText {
            visible: !!root.inventory?.partial
            muted: true
            text: "Only one app list answered. Some apps may be missing."
        }
        Filters {
            id: filters
            visible: !!root.inventory && implicitWidth <= head.width
            accessibleName: "Show apps from"
            model: root.sources
            Binding on currentIndex { value: root.filterIndex }
            onActivated: index => root.source = root.sources[index].id
        }
        GridLayout {
            visible: !!root.inventory
            columns: head.narrow ? 2 : 3
            columnSpacing: LithicTokens.space.s4
            rowSpacing: LithicTokens.space.s3
            Layout.fillWidth: true
            RowLayout {
                Layout.columnSpan: head.narrow ? 2 : 1
                Layout.fillWidth: true
                spacing: LithicTokens.space.s3
                Search {
                    id: find
                    objectName: "appFilter"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 100
                    placeholderText: "Find an installed app"
                    accessibleName: "Find an installed app"
                    onTextChanged: root.query = text
                }
                Shortcut {
                    sequences: [StandardKey.Find]
                    onActivated: {
                        root.positionViewAtBeginning()
                        find.forceActiveFocus()
                        find.selectAll()
                    }
                }
                Choice {
                    visible: !filters.visible
                    Accessible.name: "Show apps from"
                    options: root.sources.map(option => option.label + "  " + option.count)
                    Binding on currentIndex { value: root.filterIndex }
                    onSelected: index => root.source = root.sources[index].id
                }
            }
            Segmented {
                accessibleName: "Sort apps"
                model: ["Largest first", "A to Z"]
                currentIndex: root.byName ? 1 : 0
                onActivated: index => root.byName = index === 1
            }
            RowLayout {
                Layout.fillWidth: head.narrow
                Layout.alignment: Qt.AlignRight
                spacing: LithicTokens.space.s2
                Item { visible: head.narrow; Layout.fillWidth: true }
                Label { text: "Group by size"; typeRole: "detail" }
                Toggle {
                    checked: root.bySize
                    Accessible.name: "Group apps by size"
                    onToggled: root.bySize = checked
                }
            }
        }
        BodyText {
            visible: !!root.inventory && !root.count
            text: root.query.trim() ? "No app matches “" + root.query.trim() + "”." : "No matching apps."
            muted: true
        }
        Item { implicitHeight: 1 }
    }

    delegate: Column {
        id: group
        required property var modelData
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        width: root.columnWidth
        // Until nested columns finish layout, give ListView a row-sized
        // estimate so it doesn't instantiate the entire inventory at once.
        height: Math.max(implicitHeight, modelData.items.length * Lithic.style.size.rowHeight)
        spacing: LithicTokens.space.s2
        GroupHeader {
            width: parent.width
            title: group.modelData.title
            count: title ? group.modelData.count : 0
        }
        Slab {
            width: parent.width
            Column {
                width: parent.width
                Repeater {
                    model: group.modelData.items
                    StorageAppRow {
                        required property var modelData
                        app: modelData.app
                        total: root.total(modelData.app)
                        host: root
                    }
                }
            }
        }
    }
    footer: Column {
        x: (root.width - width) / 2
        width: root.columnWidth
        topPadding: LithicTokens.space.s3
        bottomPadding: LithicTokens.space.s6
        Plaque {
            kind: "quiet"
            glyph: "open_in_new"
            text: "Open Ryoku apps in Settings"
            onClicked: manager.call("OpenSettings", ["ryoku-apps"])
        }
    }
}
