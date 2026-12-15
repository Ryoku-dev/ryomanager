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
    Shortcut { sequence: "Escape"; enabled: !!page.current; onActivated: page.select(null) }

    RowLayout {
        anchors.fill: parent
        spacing: 0
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 20
            visible: !page.current || !page.compact
            spacing: 12
            RowLayout {
                Layout.fillWidth: true
                visible: page.loaded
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
                Field { id: filter; placeholderText: "Program, address, port or PID" }
                Choice {
                    options: ["All connections", "Needs attention", "Internet", "Local network", "Open ports", "This computer"]
                    currentIndex: page.view
                    onSelected: index => page.view = index
                }
            }
            BodyText { visible: !!page.error; text: page.error; color: Lithic.jasper }
            Label { typeRole: "detail"; text: page.rows.length + " of " + page.sockets.length }
            TaskList {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                model: page.rows.length
                emptyMessage: page.loaded ? "No matching connections." : "Reading connections…"
                delegate: QQ.AbstractButton {
                    id: row
                    required property int index
                    readonly property var item: page.rows[index]
                    readonly property int severity: item ? page.level(item) : 0
                    width: ListView.view.width - 10
                    height: 62
                    hoverEnabled: true
                    text: item?.owner?.name || "Another account’s program"
                    onClicked: page.select(plane.selected ? null : item)
                    background: RowPlane {
                        id: plane
                        first: row.index === 0
                        last: row.index === list.count - 1
                        selected: !!row.item && page.key(row.item) === page.selected
                        hovered: row.hovered
                        held: row.down
                        focused: row.visualFocus
                    }
                    contentItem: RowLayout {
                        spacing: 12
                        ColumnLayout {
                            Layout.leftMargin: 12
                            Layout.fillWidth: true
                            spacing: 3
                            Label { Layout.fillWidth: true; text: row.text; ink: plane.ink }
                            Label {
                                Layout.fillWidth: true
                                typeRole: "detail"
                                ink: plane.selected ? plane.ink : row.severity === 2 ? Lithic.jasper : row.severity ? Lithic.amber : Lithic.fg2
                                text: row.item?.findings[0]?.text || (row.item?.reach === "open" ? "Other devices can reach it" : row.item?.state || "")
                            }
                        }
                        ColumnLayout {
                            Layout.rightMargin: 12
                            Layout.preferredWidth: row.width * 0.43
                            spacing: 3
                            Label {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignRight
                                typeRole: "monoSm"
                                ink: plane.ink
                                text: !row.item ? "" : page.listening(row.item) ? row.item.local : page.host(row.item.remote)
                            }
                            Label {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignRight
                                typeRole: "detail"
                                ink: plane.selected ? plane.ink : Lithic.fg2
                                text: row.item ? row.item.protocol + " · " + (row.item.reach === "open" ? "open port" : row.item.reach) : ""
                            }
                        }
                    }
                }
            }
            Label { visible: page.blocked.length > 0; typeRole: "row"; text: "Blocked until restart" }
            TaskList {
                visible: page.blocked.length > 0
                Layout.preferredHeight: Math.min(page.height * 0.2, page.blocked.length * 62)
                Layout.fillWidth: true
                model: page.blocked
                enabled: !page.working
                delegate: DataRow {
                    required property string modelData
                    width: ListView.view.width - 10
                    title: modelData
                    value: "Unblock"
                    interactive: true
                    onClicked: page.block(modelData)
                }
            }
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
