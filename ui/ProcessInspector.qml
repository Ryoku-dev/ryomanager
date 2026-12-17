import QtQuick
import QtQuick.Layouts
import Lithic
import "ProcessTable.js" as Table
import "Format.js" as F

PageView {
    id: pane
    required property var selection
    required property var cache
    signal choose(var group, var member)
    readonly property var group: selection?.group
    readonly property var member: selection?.member
    readonly property var item: member || group
    readonly property var lead: member || (group && Table.leader(group))
    readonly property var targets: member ? [member] : group?.members || []
    readonly property bool locked: !targets.length || targets.some(m => m.pid <= 1 || m.pid === manager.snapshot?.selfPid)
    readonly property string identity: group ? Table.identity(group, member) : ""
    readonly property bool suspended: lead?.state === "stopped"
    readonly property var windows: item?.windows || []
    property var detail: null
    property bool reading: false
    property bool busy: false
    property string detailError: ""
    property var samples: []
    property string sampled: ""
    readonly property bool proportional: detail?.memoryKind === "pss"

    function record() {
        if (!item || !identity) return
        if (sampled !== identity) {
            sampled = identity
            samples = []
            detail = null
            detailError = ""
            contentY = 0
            loadDetail()
        }
        samples = samples.slice(-59).concat([item.cpu])
    }
    onSelectionChanged: Qt.callLater(record)
    Component.onCompleted: Qt.callLater(record)

    function loadDetail() {
        if (!member || locked || reading) return
        reading = true
        const id = identity
        manager.call("ProcessDetail", [member.pid, member.startTime], result => {
            reading = false
            if (identity !== id) return loadDetail()
            if (member && result.pid === member.pid && result.startTime === member.startTime) {
                detail = result
                detailError = ""
            }
        }, reason => {
            reading = false
            if (identity === id) detailError = reason
        })
    }
    Timer {
        interval: 2000
        repeat: true
        running: !!pane.member && pane.visible && !!pane.Window.window?.visible
                 && pane.Window.window.visibility !== Window.Minimized
        onTriggered: pane.loadDetail()
    }
    function complete(message) {
        busy = false
        manager.notify(message)
        manager.refresh()
    }
    function apply(method, arg) {
        if (busy || locked) return
        busy = true
        let remaining = targets.length
        let failure = ""
        const done = reason => {
            if (reason && !failure) failure = reason
            if (--remaining === 0)
                complete(failure || (method === "SetPriority" ? "Priority updated." : "Sent " + arg + " request."))
        }
        for (const m of targets)
            manager.call(method, [m.pid, m.startTime, arg], () => done(""), done)
    }
    function requestEnd(force) {
        if (busy || locked) return
        const id = identity
        const args = member ? [member.pid, member.startTime, force] : [group.key, force]
        const method = member ? "EndProcess" : "EndGroup"
        const confirmed = new Set(targets.map(m => Table.identity(group, m)))
        const name = member ? member.name + " (PID " + member.pid + ")"
            : group.name + " (" + targets.length + (targets.length === 1 ? " process)" : " processes)")
        manager.confirm((force ? "Force stop " : "End ") + name + "?",
            force ? "The task will stop immediately. Any unsaved work will be lost."
                  : "The task will be asked to exit. Save your work first.", () => {
                if (id !== identity || busy || locked) return
                if (targets.some(m => !confirmed.has(Table.identity(group, m)))) {
                    manager.notify("The group has new processes. Review the group before ending it.")
                    return
                }
                busy = true
                manager.call(method, args, () => complete(force ? "Force stop sent." : "End request sent."), complete)
            })
    }

    RowLayout {
        Layout.fillWidth: true
        ProcessIcon {
            group: pane.group
            cache: pane.cache
            Layout.preferredWidth: 32
            Layout.preferredHeight: 32
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Label { Layout.fillWidth: true; typeRole: "section"; text: pane.item?.name || ""; wrapMode: Text.Wrap }
            Label {
                Layout.fillWidth: true
                typeRole: "detail"
                text: pane.lead ? "PID " + pane.lead.pid + " · " + (pane.member ? pane.lead.state :
                    pane.targets.length + (pane.targets.length === 1 ? " process" : " processes")) : ""
            }
        }
        IconPlaque { kind: "quiet"; accessibleName: "Close inspector"; glyph: "close"; onClicked: pane.choose(null, null) }
    }

    Flow {
        Layout.fillWidth: true
        spacing: 8
        enabled: !pane.busy
        Action {
            text: pane.suspended ? "Resume" : "Suspend"
            enabled: !pane.locked
            onClicked: pane.apply("SignalProcess", pane.suspended ? "resume" : "suspend")
        }
        Action { text: "End task"; enabled: !pane.locked; onClicked: pane.requestEnd(false) }
        Action { text: "Force stop"; enabled: !pane.locked; danger: true; onClicked: pane.requestEnd(true) }
        Action {
            text: "Open location"
            kind: "quiet"
            glyph: "folder_open"
            enabled: !pane.locked && !!(pane.lead?.exe || pane.lead?.cwd)
            onClicked: manager.call("OpenLocation", [pane.lead.pid, pane.lead.startTime])
        }
        Action {
            text: "Copy command"
            kind: "quiet"
            glyph: "content_copy"
            enabled: !!pane.lead?.command
            onClicked: {
                manager.copy(pane.lead.command)
                manager.notify("Command copied.")
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        BodyText { text: "Nice value"; typeRole: "row" }
        Stepper {
            id: priority
            accessibleName: "Nice value"
            enabled: !pane.busy && !pane.locked
            from: -20
            to: 19
            value: pane.lead?.nice ?? 0
            onValueModified: {
                pane.apply("SetPriority", value)
                value = Qt.binding(() => pane.lead?.nice ?? 0)
            }
        }
    }
    BodyText {
        typeRole: "detail"
        muted: true
        text: pane.locked ? "Protected process. Changes are disabled."
            : "Lower values give the task higher priority. Raising priority may require root."
    }
    Panel {
        title: "CPU  ·  " + F.percent(pane.item?.cpu)
        Chart { values: pane.samples }
        TaskFacts {
            facts: [["Disk read", F.rate(pane.item?.diskRead)], ["Disk write", F.rate(pane.item?.diskWrite)],
                ["GPU", F.percent(pane.item?.gpu)], ["Energy", pane.item?.energy.replace("-", " ")],
                ["Connections", pane.item?.connections ?? "—"], ["Threads", pane.item?.threads]]
        }
    }
    Panel {
        title: "Memory"
        BodyText {
            text: F.bytes(pane.proportional ? pane.detail.memory : pane.item?.memory)
                + " of " + F.bytes(manager.snapshot?.memory.total)
        }
        BladeMeter {
            Layout.fillWidth: true
            value: ((pane.proportional ? pane.detail.memory : pane.item?.memory) || 0) / Math.max(1, manager.snapshot?.memory.total || 0)
        }
        TaskFacts {
            visible: !!pane.member
            facts: [["PSS", F.bytes(pane.proportional ? pane.detail.memory : null)],
                ["Anonymous", F.bytes(pane.detail?.rssAnon)], ["File", F.bytes(pane.detail?.rssFile)],
                ["Shared", F.bytes(pane.detail?.rssShmem)], ["Swap", F.bytes(pane.detail?.swap)]]
        }
        BodyText {
            typeRole: "detail"
            muted: true
            text: pane.member ? "The list shows private memory. PSS counts this process’s share of shared pages."
                : "The group total uses private memory. Select a member to see its precise share of shared pages and counters."
        }
        BodyText {
            visible: !!text
            muted: true
            text: pane.detailError || (pane.member && !pane.proportional ? manager.snapshot?.limits?.pss || "" : "")
        }
    }

    Panel {
        title: pane.member ? "Process" : "Group leader"
        TaskFacts {
            facts: [["User", pane.lead?.user], ["Started", F.time((pane.lead?.startedAt || 0) * 1000)],
                ["Uptime", pane.lead?.startedAt ? F.duration(Date.now() / 1000 - pane.lead.startedAt) : "—"],
                ["Unit", pane.lead?.unit || "—"], ["Executable", pane.lead?.exe || "—"],
                ["Working directory", pane.lead?.cwd || "—"], ["Command", pane.lead?.command || "—"],
                ["Open files", pane.member ? F.number(pane.detail?.fds) : null],
                ["Context switches", pane.member ? F.number(pane.detail?.ctxSwitches) : null],
                ["OOM score", pane.member ? pane.detail?.oomScore ?? "—" : null],
                ["Nice / priority", pane.lead ? pane.lead.nice + " / " + pane.lead.priority : ""],
                ["Last CPU", pane.lead?.lastCpu ?? "—"]]
        }
    }
    Panel {
        visible: pane.windows.length > 0
        title: "Windows  ·  " + pane.windows.length
        rows: true
        Repeater {
            model: pane.windows.length
            delegate: DataRow {
                required property int index
                readonly property var win: pane.windows[index]
                first: index === 0
                last: index === pane.windows.length - 1
                title: win?.title || win?.appId || ""
                detail: win ? win.workspace + " · " + win.output : ""
            }
        }
    }
    Panel {
        visible: !pane.member && pane.targets.length > 0
        title: "Members  ·  " + pane.targets.length
        rows: true
        TaskList {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(320, Math.max(pane.targets.length * 64, contentHeight))
            model: pane.member ? 0 : pane.targets.length
            delegate: DataRow {
                required property int index
                readonly property var proc: pane.targets[index]
                width: ListView.view.width - ListView.view.railWidth
                first: index === 0
                last: index === pane.targets.length - 1
                title: proc?.name || ""
                detail: "PID " + (proc?.pid ?? "")
                value: F.percent(proc?.cpu)
                interactive: true
                onClicked: pane.choose(pane.group, proc)
            }
        }
    }
}
