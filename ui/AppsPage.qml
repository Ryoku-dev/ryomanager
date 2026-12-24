import QtQuick
import QtQuick.Layouts
import Lithic
import "Apps.js" as Apps
import "Format.js" as F

// Everything installed on this computer, whichever package manager put it there.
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
    property int reading: 0
    property bool changing: false
    property string source: ""
    property string kind: ""
    property string query: ""
    property bool byName: false
    property bool bySize: false
    property var icons: new Map()
    readonly property var apps: inventory?.apps || []
    readonly property var kinds: Apps.filters(apps)
    readonly property int kindIndex: Math.max(0, kinds.findIndex(option => option.id === kind))
    readonly property var places: Apps.places(apps)
    readonly property int placeIndex: Math.max(0, places.findIndex(option => option.id === source))
    readonly property var own: apps.filter(app => Apps.kindOf(app) !== "system")
    readonly property var found: Apps.matches(apps, query)
    readonly property var results: Apps.groups(found, {query, kind, source, byName, bySize}, app => total(app, orderUsage))
    readonly property int shown: results.reduce((sum, group) => sum + group.rows.length, 0)
    // what the search finds outside the chosen filters
    readonly property int elsewhere: query.trim() && (kind || source) ? found.length - shown : 0
    readonly property bool idle: !job && !changing
    readonly property real columnWidth: Math.max(1, width - 48)

    // Each visible group uses the same SettingRow and Slab as Hub. Limit the
    // number of rows a ListView delegate creates on a large system.
    function sections() {
        const result = []
        const chunk = 16
        for (const group of results) {
            for (let i = 0; i < group.rows.length; i += chunk) {
                result.push({title: i === 0 ? group.title : "", count: group.rows.length,
                    items: group.rows.slice(i, i + chunk)})
            }
        }
        return result
    }

    function total(app, from = usage) {
        const use = from[app.key]
        return app.bytes + (use?.data || 0) + (use?.cache || 0)
    }

    function show(next) {
        inventory = next
        if (!places.some(option => option.id === source)) source = ""
        if (!kinds.some(option => option.id === kind)) kind = ""
    }

    function failed(error) {
        changing = false
        pendingKey = ""
        manager.notify(error)
    }

    // The first list comes from gpk's last scan, which may be days old. A new scan
    // takes seconds, so it follows while the page is already of use.
    function refresh() {
        const sequence = ++reading
        busy = true
        manager.call("Applications", [], result => {
            if (sequence !== root.reading) return
            show(result)
            measure()
            rescan()
        }, error => {
            if (sequence === root.reading) rescan()
        })
    }

    function rescan() {
        const sequence = ++reading
        busy = true
        manager.call("RescanApplications", [], result => {
            if (sequence !== root.reading) return
            busy = false
            if (JSON.stringify(result) === JSON.stringify(inventory)) return
            show(result)
            measure()
        }, error => {
            if (sequence !== root.reading) return
            busy = false
            manager.notify(error)
        })
    }

    // Browsing and searching are available before measuring home folders finishes.
    function measure() {
        measuring = true
        const sequence = ++measurement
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
    }

    function change(app, clear) {
        if (!idle) return
        // A scan from before the change would bring the app back.
        ++reading
        busy = false
        clearing = clear
        changing = true
        pendingKey = app.key
        blockedKey = ""
        manager.call(clear ? "ClearAppCache" : "ChangeApp", clear ? [app.key] : [app.key, "remove"], () => {
            changing = false
            pendingKey = ""
            manager.notify((clear ? Lithic.tr("%1 has an empty cache.") : Lithic.tr("%1 is removed.")).arg(app.name))
            if (clear) {
                measure()
                return
            }
            show(Object.assign({}, inventory, {apps: apps.filter(other => other.key !== app.key)}))
            rescan()
        }, error => {
            failed(error)
            rescan()
        })
    }

    function askRemove(app) {
        clearing = false
        changing = true
        pendingKey = app.key
        blockedKey = ""
        manager.call("AppNeeds", [app.key], plan => {
            changing = false
            pendingKey = ""
            const needs = plan.needs
            if (needs.length) {
                blockedKey = app.key
                const listed = needs.slice(0, 5).join(", ")
                const others = needs.length > 5 ? Lithic.tr("%1 and %2 more").arg(listed).arg(needs.length - 5) : listed
                blockedReason = (needs.length === 1 ? Lithic.tr("%1 needs %2. Remove it first.")
                    : Lithic.tr("%1 need %2. Remove them first.")).arg(others).arg(app.name)
                return
            }
            manager.confirm(Lithic.tr("Remove %1?").arg(app.name), Apps.warning(app, plan.files), () => change(app, false))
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
            if (!data && !root.changing) root.rescan()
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
                    text: root.job ? ({"remove": Lithic.tr("Removing %1 · %2"), "install": Lithic.tr("Installing %1 · %2"),
                        "update": Lithic.tr("Updating %1 · %2")}[root.job.verb] || "%1 · %2")
                        .arg(root.job.name).arg(root.job.step || Lithic.tr("Waiting for the package manager…")) : ""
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
                text: Lithic.tr("Cancel")
                onClicked: manager.call("CancelAppChange", [])
            }
        }
    }

    clip: true
    reuseItems: true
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
        // No layer here: a layered header under the software scene graph maps
        // its controls' input away from where they draw, so the tabs and search
        // lit up offset from the cursor. The brief overlap while the header
        // grows is cosmetic; a mis-aimed hover is not.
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
                    Reading { Layout.fillWidth: true; caption: Lithic.tr("Apps and tools"); value: F.number(root.own.length) }
                    Reading { Layout.fillWidth: true; caption: Lithic.tr("Their files"); value: F.bytes(root.own.reduce((sum, app) => sum + app.bytes, 0)) }
                    Reading { Layout.fillWidth: true; caption: Lithic.tr("Your data"); value: root.measuring ? "…" : F.bytes(root.dataBytes) }
                    Reading { Layout.fillWidth: true; caption: Lithic.tr("Cache"); value: root.measuring ? "…" : F.bytes(root.cacheBytes) }
                }
                Plaque {
                    kind: "quiet"
                    small: true
                    text: Lithic.tr("Refresh")
                    glyph: "refresh"
                    busy: root.busy
                    enabled: !root.busy && root.idle
                    onClicked: root.rescan()
                }
            }
        }

        RowLayout {
            visible: !root.inventory
            Layout.topMargin: LithicTokens.space.s4
            Working { active: root.busy; visible: active }
            BodyText {
                text: root.busy ? Lithic.tr("Looking for everything installed here…") : Lithic.tr("Could not read what is installed.")
                muted: true
            }
            Plaque { visible: !root.busy; kind: "tonal"; glyph: "refresh"; text: Lithic.tr("Retry"); onClicked: root.refresh() }
        }
        BodyText {
            visible: !!root.inventory?.partial
            muted: true
            text: Lithic.tr("Not every package manager answered, so something may be missing here.")
        }
        RowLayout {
            visible: !!root.inventory
            Layout.fillWidth: true
            spacing: LithicTokens.space.s3
            Search {
                id: find
                objectName: "appFilter"
                Layout.fillWidth: true
                Layout.minimumWidth: 100
                placeholderText: Lithic.tr("Find an app, tool or package")
                accessibleName: Lithic.tr("Find an app, tool or package")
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
            Label { text: Lithic.tr("From"); typeRole: "detail"; inkRole: "fg2" }
            Choice {
                Layout.preferredWidth: Math.max(implicitWidth, 230)
                Accessible.name: Lithic.tr("Where it came from")
                options: root.places.map(option => option.label + "  " + option.count)
                Binding on currentIndex { value: root.placeIndex }
                onSelected: index => root.source = root.places[index].id
            }
        }
        Filters {
            id: filters
            visible: !!root.inventory && implicitWidth <= head.width
            accessibleName: Lithic.tr("What to show")
            model: root.kinds
            Binding on currentIndex { value: root.kindIndex }
            onActivated: index => root.kind = root.kinds[index].id
        }
        GridLayout {
            visible: !!root.inventory
            columns: head.narrow ? 1 : 2
            columnSpacing: LithicTokens.space.s4
            rowSpacing: LithicTokens.space.s3
            Layout.fillWidth: true
            Choice {
                visible: !filters.visible
                Layout.preferredWidth: Math.max(implicitWidth, 230)
                Accessible.name: Lithic.tr("What to show")
                options: root.kinds.map(option => option.label + "  " + option.count)
                Binding on currentIndex { value: root.kindIndex }
                onSelected: index => root.kind = root.kinds[index].id
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: LithicTokens.space.s3
                Segmented {
                    accessibleName: Lithic.tr("Sort")
                    model: [Lithic.tr("Largest first"), Lithic.tr("A to Z")]
                    currentIndex: root.byName ? 1 : 0
                    onActivated: index => root.byName = index === 1
                }
                Item { Layout.fillWidth: true }
                Label { text: Lithic.tr("Group by size"); typeRole: "detail" }
                Toggle {
                    checked: root.bySize
                    Accessible.name: Lithic.tr("Group by size")
                    onToggled: root.bySize = checked
                }
            }
        }
        BodyText {
            visible: !!root.inventory && !root.shown
            text: root.query.trim() ? Lithic.tr("Nothing here matches “%1”.").arg(root.query.trim()) : Lithic.tr("Nothing installed matches these filters.")
            muted: true
        }
        Plaque {
            visible: root.elsewhere > 0
            kind: "tonal"
            small: true
            glyph: "filter_alt_off"
            text: (root.shown ? (root.elsewhere === 1 ? Lithic.tr("Show %1 more match outside these filters") : Lithic.tr("Show %1 more matches outside these filters"))
                : (root.elsewhere === 1 ? Lithic.tr("Show %1 match outside these filters") : Lithic.tr("Show %1 matches outside these filters"))).arg(root.elsewhere)
            onClicked: root.kind = root.source = ""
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
                    AppRow {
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
        Flow {
            width: parent.width
            spacing: LithicTokens.space.s2
            Plaque {
                kind: "quiet"
                glyph: "storefront"
                text: Lithic.tr("Find new apps in Ryostore")
                onClicked: manager.call("OpenStore", [])
            }
            Plaque {
                kind: "quiet"
                glyph: "open_in_new"
                text: Lithic.tr("Open Ryoku apps in Settings")
                onClicked: manager.call("OpenSettings", ["ryoku-apps"])
            }
        }
    }
}
