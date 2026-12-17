import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQ
import Lithic
import "Format.js" as F

Item {
    id: page
    property var sockets: []
    property var blocked: []
    property bool reading: false
    property bool loaded: false
    property string error: ""
    property string working: ""
    property int blockRevision: 0
    property string selected: ""
    property var program: null
    property var registry: null
    property int view: 0
    readonly property var scopes: ["all", "flagged", "internet", "local network", "open", "this computer"]
    readonly property string query: filter.text.trim().toLowerCase()
    readonly property var rows: sockets.filter(c =>
        (!view || (view === 1 ? c.findings.length : c.reach === scopes[view]))
        && (!query || [c.protocol, c.local, c.remote, c.state, c.owner?.name, c.owner?.pid]
            .join(" ").toLowerCase().includes(query)))
    readonly property int alerts: sockets.filter(c => level(c) === 2).length
    readonly property int flagged: sockets.filter(c => c.findings.length).length
    readonly property var current: selected ? sockets.find(c => key(c) === selected) : null
    readonly property var owner: current?.owner
    readonly property bool outside: !!current && !listening(current) && current.reach !== "this computer"
    readonly property string remote: current ? current.remote.slice(0, current.remote.lastIndexOf(":")).replace(/^\[|\]$/g, "") : ""
    readonly property bool compact: width < 810

    function level(c) {
        return c.findings.some(f => f.level === "alert") ? 2 : c.findings.length ? 1 : 0
    }
    function key(c) {
        return [c.protocol, c.local, c.remote, c.owner?.pid, c.owner?.startTime].join("|")
    }
    function listening(c) { return c.state === "Listening" || c.state === "Bound" }
    function host(endpoint) { return endpoint.endsWith(":0") ? "Any address" : endpoint }

    function refresh() {
        if (reading || working) return
        reading = true
        manager.call("Connections", [], result => {
            sockets = (result || []).sort((a, b) => level(b) - level(a))
            if (!current) selected = ""
            loaded = true
            error = ""
            reading = false
        }, reason => {
            error = reason
            reading = false
        })
        const revision = ++blockRevision
        manager.call("Blocked", [], result => {
            if (revision === blockRevision) blocked = result || []
        })
    }
    function select(c) {
        const id = c ? key(c) : ""
        selected = id
        registry = null
        program = null
        inspector.contentY = 0
        if (c?.owner) {
            manager.call("ConnectionProgram", [c.owner.pid, c.owner.startTime], detail => {
                if (selected === id) program = detail
            }, reason => { if (selected === id) manager.notify(reason) })
        }
    }
    function run(method, args, status, message) {
        if (working) return
        const id = selected
        working = status
        manager.call(method, args, result => {
            working = ""
            if (method === "LookUpAddress") {
                if (selected === id) registry = result
                return
            }
            if (method === "BlockAddress" || method === "UnblockAddress") {
                ++blockRevision
                blocked = result || []
            }
            manager.notify(message)
            refresh()
        }, reason => {
            working = ""
            manager.notify(reason)
        })
    }
    function block(address) {
        if (blocked.includes(address)) {
            run("UnblockAddress", [address], "Unblocking…", address + " is allowed again.")
            return
        }
        manager.confirm("Block " + address + "?", "This stops traffic to and from this address for every program until restart.",
            () => run("BlockAddress", [address], "Blocking…", address + " is blocked until restart."))
    }
    function cut(c) {
        manager.confirm("Cut this connection?", "Disconnect from " + c.remote + ". The program may connect again.",
            () => run("CutConnection", [c.protocol, c.local, c.remote], "Disconnecting…", "Connection closed."))
    }
    function end(c) {
        const force = level(c) === 2
        manager.confirm((force ? "Force stop " : "End ") + c.owner.name + "?",
            "This closes every connection held by PID " + c.owner.pid + ". Unsaved work may be lost.",
            () => run("EndProcess", [c.owner.pid, c.owner.startTime, force], "Ending program…", c.owner.name + " was told to stop."))
    }

    Component.onCompleted: refresh()
    Timer {
        interval: 3000
        repeat: true
        running: page.visible && !!page.Window.window?.visible && page.Window.window.visibility !== Window.Minimized
        onTriggered: page.refresh()
    }
    Shortcut { sequences: [StandardKey.Find]; onActivated: { page.select(null); filter.forceActiveFocus() } }
    Shortcut { sequence: "Escape"; enabled: !!page.current && !manager.drawerOpen; onActivated: page.select(null) }

    RowLayout {
        anchors.fill: parent
        spacing: 0
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 24
            Layout.topMargin: 8
            Layout.bottomMargin: page.height < 440 ? 8 : 24
            Layout.rightMargin: page.current ? 0 : 24
            visible: !page.current || !page.compact
            spacing: page.height < 440 ? LithicTokens.space.s2 : LithicTokens.space.s3
            RowLayout {
                Layout.fillWidth: true
                visible: page.loaded
                spacing: LithicTokens.space.s3
                Glyph {
                    name: page.alerts ? "warning" : page.flagged ? "info" : "verified_user"
                    ink: page.alerts ? Lithic.jasper : page.flagged ? Lithic.amber : Lithic.jade
                    size: 24
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Label {
                        Layout.fillWidth: true
                        typeRole: "row"
                        inkRole: page.alerts ? "jasper" : "fg"
                        text: page.alerts ? page.alerts + " suspicious " + (page.alerts === 1 ? "connection" : "connections")
                            : page.flagged ? "Connections worth reviewing" : "Nothing suspicious found"
                    }
                    Label {
                        Layout.fillWidth: true
                        typeRole: "detail"
                        text: page.flagged ? (page.sockets[0]?.owner?.name || "Hidden program")
                            + " · " + (page.sockets[0]?.findings[0]?.text || "") : page.sockets.length + " connections checked"
                    }
                }
                Action {
                    visible: page.flagged > 0
                    text: "Review"
                    kind: "quiet"
                    glyph: "arrow_forward"
                    onClicked: {
                        filter.text = ""
                        page.view = 1
                        page.select(page.sockets[0])
                        list.positionViewAtBeginning()
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: LithicTokens.space.s3
                Search {
                    id: filter
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    accessibleName: "Filter connections"
                    selectByMouse: true
                    placeholderText: width < 260 ? "Filter connections" : "Program, address, port or PID"
                    shortcutHint: width > 355 ? "Ctrl F" : ""
                }
                Choice {
                    Accessible.name: "Connection scope"
                    Layout.preferredWidth: 188
                    options: ["All connections", "Needs attention", "Internet", "Local network", "Open ports", "This computer"]
                    currentIndex: page.view
                    onSelected: index => page.view = index
                }
            }
            BodyText { visible: !!page.error; text: page.error; color: Lithic.jasper }
            TaskHeading { title: "Network activity"; count: page.rows.length + " of " + page.sockets.length }
            TaskTable {
                Layout.maximumHeight: Math.max(72, list.contentHeight) + inset * 2
                Layout.preferredHeight: Math.min(page.height, Layout.maximumHeight)
                TaskList {
                    id: list
                    anchors.fill: parent
                    model: page.rows.length
                    loading: !page.loaded
                    emptyMessage: page.loaded ? "No matching connections." : "Reading connections…"
                    delegate: QQ.AbstractButton {
                        id: row
                        required property int index
                        readonly property var item: page.rows[index]
                        readonly property int severity: item ? page.level(item) : 0
                        width: list.width - list.railWidth
                        height: 65
                        hoverEnabled: true
                        text: item?.owner?.name || "Another account’s program"
                        onClicked: page.select(plane.selected ? null : item)
                        // arrows, Home and End move between rows as on Processes; open details follow
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                row.click()
                                event.accepted = true
                                return
                            }
                            const last = list.count - 1
                            const next = {[Qt.Key_Up]: index - 1, [Qt.Key_Down]: index + 1, [Qt.Key_Home]: 0, [Qt.Key_End]: last}[event.key]
                            if (next === undefined) return
                            event.accepted = true
                            const target = Math.max(0, Math.min(last, next))
                            list.positionViewAtIndex(target, ListView.Contain)
                            list.itemAtIndex(target)?.forceActiveFocus(Qt.TabFocusReason)
                            if (page.current) page.select(page.rows[target])
                        }
                        background: TaskRowPlane {
                            id: plane
                            first: row.index === 0
                            last: row.index === list.count - 1
                            selected: !!row.item && page.key(row.item) === page.selected
                            hovered: row.hovered
                            held: row.down
                            focused: row.visualFocus
                        }
                        contentItem: RowLayout {
                            spacing: LithicTokens.space.s3
                            Glyph {
                                Layout.leftMargin: LithicTokens.space.s3
                                name: row.severity ? "warning" : row.item?.reach === "internet" ? "language"
                                    : row.item?.reach === "open" ? "podcasts" : "lan"
                                ink: plane.selected ? plane.titleInk : row.severity === 2 ? Lithic.jasper : row.severity ? Lithic.amber : Lithic.fg3
                                size: 20
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 3
                                Label { Layout.fillWidth: true; typeRole: "row"; text: row.text; ink: plane.titleInk }
                                Label {
                                    Layout.fillWidth: true
                                    typeRole: "detail"
                                    ink: plane.selected ? plane.titleInk : row.severity === 2 ? Lithic.jasper : row.severity ? Lithic.amber : Lithic.fg2
                                    text: row.item?.findings[0]?.text || (row.item?.reach === "open" ? "Other devices can reach it" : row.item?.state || "")
                                }
                            }
                            ColumnLayout {
                                Layout.rightMargin: 12
                                Layout.fillWidth: false
                                Layout.preferredWidth: row.width * 0.43
                                spacing: 3
                                Label {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignRight
                                    typeRole: "monoSm"
                                    ink: plane.titleInk
                                    text: !row.item ? "" : page.listening(row.item) ? row.item.local : page.host(row.item.remote)
                                }
                                Label {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignRight
                                    typeRole: "detail"
                                    ink: plane.detailInk
                                    text: row.item ? row.item.protocol + " · " + (row.item.reach === "open" ? "open port" : row.item.reach) : ""
                                }
                            }
                        }
                    }
                }
            }
            TaskHeading {
                visible: page.blocked.length > 0
                title: "Blocked until restart"
                count: String(page.blocked.length)
            }
            TaskList {
                visible: page.blocked.length > 0
                // the estimates fit Lithic's rows; a taller row in another style still shows whole
                Layout.preferredHeight: Math.min(page.height < 440 ? Math.max(47, Lithic.style.size.rowHeight) : page.height * 0.19,
                                                 Math.max(page.blocked.length * 53, contentHeight))
                Layout.fillWidth: true
                model: page.blocked
                enabled: !page.working
                delegate: DataRow {
                    required property string modelData
                    required property int index
                    width: ListView.view.width - ListView.view.railWidth
                    first: index === 0
                    last: index === page.blocked.length - 1
                    title: modelData
                    value: "Unblock"
                    interactive: true
                    onClicked: page.block(modelData)
                }
            }
            Item { Layout.fillHeight: true; Layout.preferredHeight: 0 }
        }

        PageView {
            id: inspector
            visible: !!page.current
            Layout.preferredWidth: page.compact ? page.width : Math.min(440, page.width * 0.46)
            Layout.fillHeight: true
            RowLayout {
                Layout.fillWidth: true
                Label {
                    Layout.fillWidth: true
                    typeRole: "section"
                    text: page.owner?.name || "Another account’s program"
                }
                IconPlaque { glyph: "close"; kind: "quiet"; accessibleName: "Close details"; onClicked: page.select(null) }
            }
            BodyText {
                muted: true
                text: page.current ? (page.owner ? "PID " + page.owner.pid + " · " : "") + page.current.protocol + " · " + page.current.state : ""
            }
            Repeater {
                model: page.current?.findings || []
                delegate: BodyText {
                    required property var modelData
                    text: modelData.text
                    color: modelData.level === "alert" ? Lithic.jasper : Lithic.amber
                }
            }
            Flow {
                Layout.fillWidth: true
                spacing: 8
                enabled: !page.working
                Action {
                    visible: page.outside && !!page.current?.protocol.startsWith("TCP")
                    text: "Cut connection"
                    danger: true
                    onClicked: page.cut(page.current)
                }
                Action {
                    visible: page.outside
                    text: page.blocked.includes(page.remote) ? "Unblock address" : "Block address"
                    onClicked: page.block(page.remote)
                }
                Action {
                    visible: !!page.owner
                    enabled: !!page.owner && page.owner.pid > 1 && page.owner.pid !== manager.snapshot?.selfPid
                    text: "End program"
                    danger: true
                    onClicked: page.end(page.current)
                }
                Action {
                    visible: !!page.owner
                    text: "Show process"
                    kind: "quiet"
                    glyph: "arrow_forward"
                    onClicked: manager.inspect(page.owner.pid, page.owner.startTime)
                }
            }
            BodyText { visible: !!page.working; text: page.working }
            Panel {
                title: "Where it goes"
                TaskFacts {
                    facts: [["This computer", page.current?.local],
                        ["Other side", page.current && !page.listening(page.current) ? page.host(page.current.remote) : ""],
                        ["Run by", page.registry?.owner], ["Network", page.registry?.network],
                        ["Country", page.registry?.country], ["Names", page.registry?.names?.join(", ")],
                        ["Report abuse to", page.registry?.contact]]
                }
                Action {
                    id: lookup
                    visible: page.current?.reach === "internet" && !page.registry
                    enabled: !page.working
                    text: "Find out who runs it"
                    onClicked: page.run("LookUpAddress", [page.remote], "Asking the address registry…", "")
                }
                BodyText { visible: lookup.visible; muted: true; text: "Sends only this address to the public address registry." }
            }
            Panel {
                visible: !!page.program
                title: "The program"
                TaskFacts {
                    facts: [["Program file", page.program?.exe],
                        ["Installed by", page.program?.package || "Not from a package manager"],
                        ["Command", page.program?.command], ["Account", page.program?.user],
                        ["Started by", page.program?.parents?.join(" ← ")],
                        ["Running since", page.program?.started ? F.time(page.program.started) : ""],
                        ["File changed", page.program?.changed ? F.time(page.program.changed) : ""]]
                }
            }
            BodyText { visible: !page.owner; muted: true; text: "This program belongs to another account or the system. Its details are hidden." }
        }
    }
}
