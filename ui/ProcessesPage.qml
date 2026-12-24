import QtQuick
import QtQuick.Controls as QQ
import QtQuick.Layouts
import Lithic
import "ProcessTable.js" as Table
import "Format.js" as F

Item {
    id: page
    property int view: 0
    property string sortKey: "cpu"
    property bool descending: true
    property var expanded: []
    property var collapsed: []
    property var columns: Table.columns.slice(0, 7).map(c => c.key)
    // heads under seven letters are stamped, as Heading draws them
    Label { id: stampProbe; visible: false; typeRole: "caption"; stamp: true }
    Label { id: headProbe; visible: false; typeRole: "caption" }
    Label { id: cellProbe; visible: false; typeRole: "detail"; numeric: true }
    FontMetrics { id: stampFont; font: stampProbe.font }
    FontMetrics { id: headFont; font: headProbe.font }
    FontMetrics { id: cellFont; font: cellProbe.font }
    // a column grows to its translated head and words; English keeps its widths
    function fitWidth(c) {
        const words = c.key === "status" ? Table.states : c.key === "energy" ? Table.bands : []
        const room = (word, metrics, pad) => Lithic.tr(word) === word ? 0
            : Math.ceil(metrics.advanceWidth(Lithic.tr(word))) + pad
        const head = Lithic.tr(c.label)
        // 8 for the head's sort arrow and air; 18 for a cell's margins
        return Math.max(c.width, room(c.label, head.length < 7 ? stampFont : headFont, head.length < 7 ? 24 : 20),
                        ...words.map(w => room(w, cellFont, 18)))
    }
    readonly property var shown: {
        const ordered = Table.columns.filter(c => columns.includes(c.key))
            .map(c => ({key: c.key, label: c.label, width: fitWidth(c)}))
        // Put the two busiest counters beside the name in a narrow page. Measured without the
        // inspector, so opening it does not shuffle the columns under the pointer.
        if (page.width - 48 < 800) {
            const priority = ["cpu", "memory"]
            return ordered.filter(c => priority.includes(c.key)).concat(ordered.filter(c => !priority.includes(c.key)))
        }
        const natural = ordered.reduce((total, c) => total + c.width, 0)
        const room = Math.max(0, list.width - list.railWidth - 422 - natural)
        if (!ordered.length || !room) return ordered
        const extra = Math.min(42, Math.floor(room / ordered.length))
        return ordered.map(c => ({key: c.key, label: c.label, width: c.width + extra}))
    }
    readonly property int metricsWidth: shown.reduce((w, c) => w + c.width, 0)
    readonly property int nameWidth: {
        // Start at a whole column boundary, with more columns reachable by scrolling.
        let available = list.width - list.railWidth
        const minimum = available < 500 ? 198 : 235
        for (const column of shown) {
            if (available - column.width < minimum) break
            available -= column.width
        }
        return Math.max(minimum, available)
    }
    readonly property var icons: new Map()
    readonly property var groups: manager.snapshot?.groups || []
    readonly property string query: filter.text.trim().toLowerCase()
    readonly property var projection: Table.project(groups, view, query, sortKey, descending, expanded, collapsed)
    // while the pointer is over the table its rows stay put; the values still update
    property var heldIds: []
    readonly property var rows: heldIds.length ? Table.holdOrder(projection.rows, heldIds) : projection.rows
    property string selection: ""
    readonly property var selected: {
        if (!selection) return null
        for (const group of groups) {
            if (Table.identity(group, null) === selection) return {group, member: null}
            if (selection.startsWith("p:")) {
                const member = group.members.find(m => Table.identity(group, m) === selection)
                if (member) return {group, member}
            }
        }
        return null
    }
    readonly property bool compact: width < 830
    readonly property bool inspecting: !!selected
    property string cursor: ""

    function toggle(items, key) {
        return items.includes(key) ? items.filter(v => v !== key) : items.concat([key])
    }
    function sort(key) {
        if (sortKey === key) descending = !descending
        else {
            sortKey = key
            descending = !["name", "status", "user", "unit", "command"].includes(key)
        }
        list.positionViewAtBeginning()
    }
    function expand(row) {
        if (row.section) collapsed = toggle(collapsed, row.section)
        else if (!row.member) expanded = toggle(expanded, row.group.key)
    }
    function select(group, member) {
        selection = group ? Table.identity(group, member) : ""
        cursor = selection
        if (group && member && view < 2 && !expanded.includes(group.key))
            expanded = expanded.concat([group.key])
        if (!group) list.forceActiveFocus()
    }
    function reveal() {
        const index = rows.findIndex(row => row.id === cursor)
        if (index >= 0) list.positionViewAtIndex(index, ListView.Contain)
    }
    function openTarget() {
        if (!manager.snapshot || (!manager.targetGroup && !manager.targetPid)) return
        const id = manager.targetPid ? "p:" + manager.targetPid + ":" + manager.targetStart : "g:" + manager.targetGroup
        manager.targetPid = 0
        manager.targetStart = 0
        manager.targetGroup = ""
        selection = id
        if (selected) {
            filter.clear()
            if (!selected.member && view >= 2) view = 0
            collapsed = collapsed.filter(section => section !== selected.group.category)
            select(selected.group, selected.member)
            Qt.callLater(reveal)
        } else {
            selection = ""
            manager.notify(Lithic.tr("That process is no longer in the latest sample."))
        }
    }
    Component.onCompleted: openTarget()
    onGroupsChanged: Qt.callLater(openTarget)
    function clearMissingSelection() {
        if (selection && !selected) select(null, null)
    }
    onSelectedChanged: if (!selected) Qt.callLater(clearMissingSelection)
    Connections {
        target: manager
        function onTargetPidChanged() { Qt.callLater(page.openTarget) }
        function onTargetGroupChanged() { Qt.callLater(page.openTarget) }
    }
    Shortcut {
        sequences: [StandardKey.Find]
        onActivated: {
            if (page.compact) page.select(null, null)
            filter.forceActiveFocus()
        }
    }
    Shortcut { sequence: "Escape"; enabled: page.inspecting && !manager.drawerOpen; onActivated: page.select(null, null) }

    function navigate(event) {
        if (!rows.length) return
        const index = rows.findIndex(r => r.id === cursor)
        const row = rows[index]
        const key = event.key
        if (key === Qt.Key_Up || key === Qt.Key_Down || key === Qt.Key_Home || key === Qt.Key_End) {
            const next = rows[key === Qt.Key_Home ? 0 : key === Qt.Key_End ? rows.length - 1 :
                Math.max(0, Math.min(rows.length - 1, index + (key === Qt.Key_Up ? -1 : 1)))]
            cursor = next.id
            if (!next.section && !compact) select(next.group, next.member)
        } else if (!row) return
        else if (key === Qt.Key_Right && !row.expanded) expand(row)
        else if (key === Qt.Key_Left) {
            if (row.member && view < 2) select(row.group, null)
            else if (row.member && view === 3) {
                const parent = rows.find(r => r.member.pid === row.member.parentPid)
                if (parent) select(parent.group, parent.member)
            } else if (row.expanded) expand(row)
        } else if (key === Qt.Key_Enter || key === Qt.Key_Return || key === Qt.Key_Space) {
            if (row.section) expand(row)
            else select(row.group, row.member)
        } else if (key === Qt.Key_Delete && row.id === selection && inspector.item)
            (inspector.item as ProcessInspector).requestEnd(false)
        else return
        event.accepted = true
        Qt.callLater(reveal)
    }

    // Share one tip between the visible cells. A tooltip per metric would
    // allocate hundreds of popups on the first sample.
    Tooltip {
        id: hint
        visible: !!anchorItem
        property HoverHandler sourceHandler: null
        anchorItem: sourceHandler?.parent || null
        text: (sourceHandler as HintArea)?.description || ""
    }
    component HintArea: HoverHandler {
        required property string description
        enabled: !!description
        onHoveredChanged: {
            if (hovered) hint.sourceHandler = this
            else if (hint.sourceHandler === this) hint.sourceHandler = null
        }
    }

    component Heading: QQ.AbstractButton {
        id: heading
        required property string column
        readonly property string hintText: column === "memory"
            ? Lithic.tr("Private memory excludes shared file pages. Select a process for its proportional share (PSS).") : ""
        HintArea { description: parent.hintText }
        readonly property var total: Table.total(manager.snapshot, column)
        height: 48
        hoverEnabled: true
        onClicked: page.sort(column)
        background: RowPlane {
            hovered: heading.hovered
            held: heading.down
            focused: heading.visualFocus
            bare: true
        }
        contentItem: Column {
            spacing: 1
            Label {
                width: parent.width
                height: 21
                horizontalAlignment: Text.AlignHCenter
                text: heading.total == null ? "" : F.percent(heading.total)
                numeric: true
                typeRole: "row"
            }
            Label {
                width: parent.width
                leftPadding: heading.column === "name" ? LithicTokens.space.s3 : 0
                horizontalAlignment: heading.column === "name" ? Text.AlignLeft : Text.AlignHCenter
                text: heading.text + (page.sortKey === heading.column ? (page.descending ? " ↓" : " ↑") : "")
                typeRole: "caption"
                stamp: heading.text.length < 7
                inkRole: page.sortKey === heading.column ? "goldInk" : "fg3"
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0
        ColumnLayout {
            id: workspace
            Layout.margins: 24
            Layout.topMargin: 8
            Layout.rightMargin: page.inspecting ? 0 : 24
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: page.height < 440 ? LithicTokens.space.s2 : LithicTokens.space.s3
            visible: !page.compact || !page.inspecting
            RowLayout {
                Layout.fillWidth: true
                spacing: LithicTokens.space.s2
                Search {
                    id: filter
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    selectByMouse: true
                    accessibleName: Lithic.tr("Search processes")
                    shortcutHint: width > 375 ? "Ctrl F" : ""
                    placeholderText: width > 305 ? Lithic.tr("Name, command, PID or window") : Lithic.tr("Filter processes")
                    onAccepted: {
                        list.forceActiveFocus()
                        page.cursor = page.rows.find(r => !r.section)?.id || ""
                        page.reveal()
                    }
                }
                Choice {
                    Accessible.name: Lithic.tr("Group processes")
                    Layout.preferredWidth: Math.max(implicitWidth, 164)
                    options: [Lithic.tr("By type"), Lithic.tr("Groups"), Lithic.tr("All processes"), Lithic.tr("Process tree")]
                    currentIndex: page.view
                    onSelected: index => {
                        page.view = index
                        page.select(null, null)
                        list.positionViewAtBeginning()
                    }
                }
                Action {
                    id: choose
                    text: Lithic.tr("Columns")
                    kind: "quiet"
                    glyph: workspace.width < 560 ? "" : "view_column"
                    onClicked: picker.toggle()
                    // the library's popover opens in each style's own way, and a press outside
                    // only closes it: the plain popup it replaces let that press reach the table
                    Popover {
                        id: picker
                        objectName: "columnPicker"
                        anchorItem: choose
                        toggleItem: choose
                        opener: choose
                        dismissOnly: true
                        CutRect {
                            implicitWidth: Math.min(360, page.width - 40)
                            implicitHeight: options.implicitHeight + 32
                            part: "popover"
                            fill: Lithic.paint("menu")
                            strokeColor: Lithic.paint("menuStroke")
                            strokeWidth: 1
                            shadow: "menu"
                            Flickable {
                                id: optionScroll
                                anchors.fill: parent
                                anchors.margins: 16
                                clip: true
                                contentHeight: options.implicitHeight
                                boundsBehavior: Flickable.StopAtBounds
                                GridLayout {
                                    id: options
                                    columns: 2
                                    rowSpacing: 10
                                    columnSpacing: 12
                                    width: parent.width
                                    Repeater {
                                        model: Table.columns
                                        delegate: Toggle {
                                            required property var modelData
                                            text: Lithic.tr(modelData.label)
                                            checked: page.columns.includes(modelData.key)
                                            onToggled: page.columns = page.toggle(page.columns, modelData.key)
                                        }
                                    }
                                }
                                ScrollRail {
                                    parent: optionScroll
                                    anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                                    flickable: optionScroll
                                }
                            }
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: LithicTokens.space.s3
                TaskHeading {
                    title: page.view >= 2 ? Lithic.tr("Tasks") : workspace.width < 565 ? Lithic.tr("Groups") : Lithic.tr("Process groups")
                    brief: String(page.projection.count)
                    count: (workspace.width > 665
                        ? Lithic.tr("%1 shown  ·  %2 processes").arg(page.projection.count).arg(manager.snapshot?.processCount ?? "—") : String(page.projection.count))
                        + (workspace.width > 950 ? "  ·  " + (manager.snapshot?.windowsSource === "shell" ? Lithic.tr("Windows linked") : Lithic.tr("Window data unavailable")) : "")
                }
                Label { visible: workspace.width > 805; text: Lithic.tr("Sampling"); typeRole: "detail" }
                Segmented {
                    accessibleName: Lithic.tr("Sampling interval")
                    Layout.preferredWidth: Math.min(implicitWidth, workspace.width * 0.65)
                    model: [Lithic.tr("Live"), Lithic.tr("1 min"), Lithic.tr("3 min")]
                    currentIndex: Math.max(0, [1000, 60000, 180000].indexOf(manager.interval))
                    onActivated: index => manager.interval = [1000, 60000, 180000][index]
                }
            }
            TaskTable {
                ColumnLayout {
                    anchors.fill: parent
                    spacing: LithicTokens.space.s1
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 48
                        clip: true
                        Row {
                            x: -list.contentX
                            Heading { column: "name"; text: Lithic.tr("Name"); width: page.nameWidth }
                            Repeater {
                                model: page.shown
                                delegate: Heading {
                                    required property var modelData
                                    text: Lithic.tr(modelData.label)
                                    column: modelData.key
                                    width: modelData.width
                                }
                            }
                        }
                    }
                    TaskList {
                        id: list
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        focus: true
                        activeFocusOnTab: true
                        keyNavigationEnabled: false
                        Keys.onPressed: event => page.navigate(event)
                        model: page.rows.length
                        loading: !manager.snapshot
                        emptyMessage: manager.snapshot ? Lithic.tr("No matching processes.") : Lithic.tr("Reading processes…")
                        flickableDirection: Flickable.AutoFlickDirection
                        contentWidth: Math.max(width, page.nameWidth + page.metricsWidth + railWidth)
                        // only when the columns overflow: always there, the bar took the clicks on
                        // the bottom of the last row even with nothing to scroll
                        QQ.ScrollBar.horizontal: QQ.ScrollBar {
                            policy: list.contentWidth > list.width ? QQ.ScrollBar.AsNeeded : QQ.ScrollBar.AlwaysOff
                        }
                        HoverHandler {
                            onHoveredChanged: page.heldIds = hovered ? page.projection.rows.map(r => r.id) : []
                        }
                        delegate: QQ.AbstractButton {
                            id: row
                            required property int index
                            readonly property var entry: page.rows[index]
                            readonly property bool section: !!entry?.section
                            readonly property var group: entry?.group
                            readonly property var member: entry?.member
                            readonly property bool highlighted: !!group && page.selection === entry.id
                            width: list.contentWidth - list.railWidth
                            height: section ? 42 : 60
                            hoverEnabled: true
                            focusPolicy: Qt.NoFocus
                            text: !entry ? "" : section ? ({apps: Lithic.tr("Apps"), background: Lithic.tr("Background"), system: Lithic.tr("System")})[entry.section] + "  ·  " + entry.count
                                : member ? member.name : group.name.replace(/\.(service|scope)$/i, "")
                            onClicked: {
                                if (!entry) return
                                list.forceActiveFocus()
                                page.cursor = entry.id
                                // a group opens by its chevron; a second click on its row only keeps it selected
                                if (section) page.expand(entry)
                                if (!section) page.select(group, member)
                            }
                            background: TaskRowPlane {
                                id: plane
                                bare: row.section
                                first: row.section || row.index === 0 || !!page.rows[row.index - 1]?.section
                                last: row.index === list.count - 1 || !!page.rows[row.index + 1]?.section
                                selected: row.highlighted
                                hovered: row.hovered
                                held: row.down
                                focused: list.activeFocus && page.cursor === row.entry?.id
                            }
                            contentItem: Row {
                                Item {
                                    width: row.section ? list.width - list.railWidth : page.nameWidth
                                    height: row.height
                                    readonly property string hintText: row.member?.command || row.group?.subtitle || ""
                                    HintArea { description: parent.hintText }
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.rightMargin: 8
                                        anchors.leftMargin: row.member ? 12 + 14 * Math.min(8, row.entry.depth) : 4
                                        spacing: 7
                                        IconPlaque {
                                            visible: !row.member
                                            small: true
                                            kind: "quiet"
                                            glyph: row.entry?.expanded ? "expand_more" : "chevron_right"
                                            accessibleName: (row.entry?.expanded ? Lithic.tr("Collapse %1") : Lithic.tr("Expand %1")).arg(row.text)
                                            focusPolicy: Qt.NoFocus
                                            onClicked: page.expand(row.entry)
                                        }
                                        ProcessIcon {
                                            visible: !!row.group && !row.member
                                            insideViewport: row.y + (row.height - height) / 2 >= list.contentY
                                                && row.y + (row.height + height) / 2 <= list.contentY + list.height
                                            group: visible ? row.group : null
                                            cache: page.icons
                                            Layout.preferredHeight: 24
                                            Layout.preferredWidth: 24
                                        }
                                        Label { visible: !!row.member && row.entry.depth > 0; text: "└"; inkRole: "fg3" }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            RowLayout {
                                                Layout.fillWidth: true
                                                Label {
                                                    Layout.fillWidth: !row.section || !Lithic.style.look.engraved
                                                    typeRole: row.section ? "group" : row.member ? "body" : "row"
                                                    ink: row.section ? Lithic.fg2 : plane.titleInk
                                                    text: row.text
                                                    Layout.minimumWidth: row.section ? implicitWidth + 6 : 0
                                                }
                                                Rectangle {
                                                    visible: row.section && Lithic.style.look.engraved
                                                    Layout.fillWidth: true
                                                    implicitHeight: Lithic.style.size.hairline
                                                    color: Lithic.vein
                                                }
                                                Label {
                                                    visible: !row.member && (row.group?.members.length || 0) > 1
                                                    typeRole: "monoSm"
                                                    text: "×" + (row.group?.members.length ?? "")
                                                    ink: plane.detailInk
                                                }
                                            }
                                            Label {
                                                Layout.fillWidth: true
                                                typeRole: "detail"
                                                visible: !!text
                                                text: row.group ? Table.subtitle(row.entry) : ""
                                                ink: plane.detailInk
                                            }
                                        }
                                    }
                                }
                                Repeater {
                                    model: page.shown
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property string key: modelData.key
                                        readonly property string hintText: {
                                            if (!row.group) return ""
                                            if (metric.truncated) return metric.text
                                            if (metric.text !== "—") return ""
                                            const reason = {disk: "io", read: "io", write: "io", gpu: "gpu.process",
                                                            connections: "connections", swap: "pss"}[key]
                                            return manager.snapshot?.limits?.[reason] || Lithic.tr("This reading is unavailable.")
                                        }
                                        HintArea { description: parent.hintText }
                                        visible: !!row.group
                                        width: modelData.width
                                        height: row.height
                                        color: Lithic.alpha(Lithic.goldInk, row.group && !row.highlighted
                                            ? 0.15 * Table.heat(row.entry, key, (manager.snapshot?.memory.total || 0)) : 0)
                                        Label {
                                            id: metric
                                            anchors { fill: parent; margins: 3 }
                                            horizontalAlignment: Text.AlignHCenter
                                            verticalAlignment: Text.AlignVCenter
                                            typeRole: "detail"
                                            numeric: true
                                            ink: row.highlighted ? plane.titleInk : text === Lithic.tr("zombie") ? Lithic.jasper
                                                : parent.key === page.sortKey ? Lithic.fg : Lithic.fg2
                                            text: row.group ? Table.format(row.entry, parent.key) : ""
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        Loader {
            id: inspector
            active: page.inspecting
            visible: active
            Layout.preferredWidth: page.compact ? page.width : Math.min(440, page.width * 0.45)
            Layout.fillHeight: true
            sourceComponent: ProcessInspector {
                selection: page.selected
                cache: page.icons
                onChoose: (group, member) => {
                    page.select(group, member)
                    Qt.callLater(page.reveal)
                }
            }
        }
    }
}
