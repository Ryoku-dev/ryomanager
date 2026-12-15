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
    readonly property var shown: Table.columns.filter(c => columns.includes(c.key))
    readonly property int metricsWidth: shown.reduce((w, c) => w + c.width, 0)
    readonly property int nameWidth: Math.max(240, list.width - metricsWidth - 10)
    readonly property var icons: new Map()
    readonly property var groups: manager.snapshot?.groups || []
    readonly property string query: filter.text.trim().toLowerCase()
    readonly property var projection: Table.project(groups, view, query, sortKey, descending, expanded, collapsed)
    readonly property var rows: projection.rows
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
            manager.notify("That process is no longer in the latest sample.")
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
    Shortcut { sequence: "Escape"; enabled: page.inspecting; onActivated: page.select(null, null) }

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
            ? "Private memory excludes shared file pages. Select a process for its proportional share (PSS)." : ""
        HintArea { description: parent.hintText }
        readonly property var total: Table.total(manager.snapshot, column)
        height: 46
        hoverEnabled: true
        onClicked: page.sort(column)
        background: RowPlane {
            hovered: heading.hovered
            held: heading.down
            focused: heading.visualFocus
            bare: true
        }
        contentItem: Label {
            leftPadding: heading.column === "name" ? 12 : 0
            horizontalAlignment: heading.column === "name" ? Text.AlignLeft : Text.AlignHCenter
            verticalAlignment: Text.AlignBottom
            bottomPadding: 4
            text: (heading.total == null ? "" : F.percent(heading.total) + "\n") + heading.text
                + (page.sortKey === heading.column ? (page.descending ? " ↓" : " ↑") : "")
            typeRole: "detail"
            inkRole: page.sortKey === heading.column ? "goldInk" : "fg2"
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0
        ColumnLayout {
            Layout.margins: 18
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10
            visible: !page.compact || !page.inspecting
            RowLayout {
                Layout.fillWidth: true
                Field {
                    id: filter
                    placeholderText: "Name, command, PID or window"
                    onAccepted: {
                        list.forceActiveFocus()
                        page.cursor = page.rows.find(r => !r.section)?.id || ""
                        page.reveal()
                    }
                }
                Choice {
                    options: ["By type", "Groups", "All processes", "Process tree"]
                    currentIndex: page.view
                    onSelected: index => {
                        page.view = index
                        page.select(null, null)
                        list.positionViewAtBeginning()
                    }
                }
                Action {
                    id: choose
                    text: "Columns"
                    onClicked: picker.open()
                    QQ.Popup {
                        id: picker
                        x: choose.width - width
                        y: choose.height + 4
                        width: Math.min(360, page.width - 40)
                        height: Math.min(page.height - 110, options.implicitHeight + 32)
                        focus: true
                        padding: 16
                        background: CutRect {
                            part: "popover"
                            fill: Lithic.stone2
                            strokeColor: Lithic.edge
                            strokeWidth: 1
                        }
                        contentItem: Flickable {
                            id: optionScroll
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
                                        text: modelData.label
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
            RowLayout {
                Layout.fillWidth: true
                Label {
                    Layout.fillWidth: true
                    typeRole: "detail"
                    text: page.projection.count + (page.view >= 2 ? " shown" : " groups") + " · "
                        + (manager.snapshot?.processCount ?? "—") + " processes"
                        + (width > 365 ? (manager.snapshot?.windowsSource === "shell" ? " · Windows linked" : " · Window data unavailable") : "")
                }
                Label { visible: page.width > 640; text: "Sampling"; typeRole: "detail" }
                Choice {
                    options: ["Live", "1 min", "3 min"]
                    currentIndex: Math.max(0, [1000, 60000, 180000].indexOf(manager.interval))
                    onSelected: index => manager.interval = [1000, 60000, 180000][index]
                }
            }
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                clip: true
                Row {
                    x: -list.contentX
                    Heading { column: "name"; text: "Name"; width: page.nameWidth }
                    Repeater {
                        model: page.shown
                        delegate: Heading {
                            required property var modelData
                            text: modelData.label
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
                emptyMessage: manager.snapshot ? "No matching processes." : "Reading processes…"
                flickableDirection: Flickable.AutoFlickDirection
                contentWidth: Math.max(width, page.nameWidth + page.metricsWidth + 10)
                QQ.ScrollBar.horizontal: QQ.ScrollBar {}
                delegate: QQ.AbstractButton {
                    id: row
                    required property int index
                    readonly property var entry: page.rows[index]
                    readonly property bool section: !!entry?.section
                    readonly property var group: entry?.group
                    readonly property var member: entry?.member
                    readonly property bool highlighted: !!group && page.selection === entry.id
                    width: list.contentWidth - 10
                    height: section ? 38 : 54
                    hoverEnabled: true
                    focusPolicy: Qt.NoFocus
                    text: !entry ? "" : section ? entry.section[0].toUpperCase() + entry.section.slice(1) + "  ·  " + entry.count
                        : member ? member.name : group.name.replace(/\.(service|scope)$/i, "")
                    onClicked: {
                        if (!entry) return
                        list.forceActiveFocus()
                        page.cursor = entry.id
                        if (section || (highlighted && !member)) page.expand(entry)
                        if (!section) page.select(group, member)
                    }
                    background: RowPlane {
                        id: plane
                        first: row.section || row.index === 0
                        last: row.index === list.count - 1
                        selected: row.highlighted
                        hovered: row.hovered
                        held: row.down
                        focused: list.activeFocus && page.cursor === row.entry?.id
                    }
                    contentItem: Row {
                        Item {
                            width: page.nameWidth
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
                                    accessibleName: (row.entry?.expanded ? "Collapse " : "Expand ") + row.text
                                    focusPolicy: Qt.NoFocus
                                    onClicked: page.expand(row.entry)
                                }
                                ProcessIcon {
                                    visible: !!row.group && !row.member
                                    group: visible ? row.group : null
                                    cache: page.icons
                                    Layout.preferredHeight: 22
                                    Layout.preferredWidth: 22
                                }
                                Label { visible: !!row.member && row.entry.depth > 0; text: "└"; inkRole: "fg3" }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label {
                                            Layout.fillWidth: true
                                            typeRole: row.section ? "row" : "body"
                                            ink: row.section ? Lithic.goldInk : plane.ink
                                            text: row.text
                                        }
                                        Label {
                                            visible: !row.member && (row.group?.members.length || 0) > 1
                                            typeRole: "detail"
                                            text: row.group?.members.length ?? ""
                                            ink: row.highlighted ? plane.ink : Lithic.fg2
                                        }
                                    }
                                    Label {
                                        Layout.fillWidth: true
                                        typeRole: "detail"
                                        visible: !!text
                                        text: row.group ? Table.subtitle(row.entry) : ""
                                        ink: row.highlighted ? plane.ink : Lithic.fg2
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
                                    return manager.snapshot?.limits?.[reason] || "This reading is unavailable."
                                }
                                HintArea { description: parent.hintText }
                                visible: !!row.group
                                width: modelData.width
                                height: row.height
                                color: Lithic.alpha(Lithic.amber, row.group && !row.highlighted
                                    ? 0.22 * Table.heat(row.entry, key, (manager.snapshot?.memory.total || 0)) : 0)
                                Label {
                                    id: metric
                                    anchors { fill: parent; margins: 3 }
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    typeRole: "detail"
                                    numeric: true
                                    ink: !row.highlighted && text === "zombie" ? Lithic.jasper : plane.ink
                                    text: row.group ? Table.format(row.entry, parent.key) : ""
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
