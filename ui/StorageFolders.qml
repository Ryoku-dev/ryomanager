import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs as Dialogs
import Lithic
import "Format.js" as F

ListView {
    id: root

    property var report: null
    property var trash: null
    property var progress: null
    property string request: ""
    property bool scanning: false
    property string working: ""
    property bool largest: false
    readonly property bool busy: scanning || working.length > 0
    readonly property var trail: {
        if (!report) return []
        const steps = [{path: report.root, name: report.root === "/" ? "This computer" : report.root}]
        for (const name of report.path.slice(report.root.length).split("/").filter(Boolean)) {
            steps.push({name, path: join(steps[steps.length - 1].path, name)})
        }
        return steps
    }

    function join(path, name) {
        return (path === "/" ? "" : path) + "/" + name
    }

    function measureTrash() {
        manager.call("Trash", [], result => trash = result)
    }

    function cancel() {
        const id = request
        request = ""
        scanning = false
        if (id) manager.call("CancelScan", [id])
    }

    function scan(path) {
        if (busy) return
        const id = Date.now().toString() + "-" + Math.random()
        request = id
        scanning = true
        progress = report = null
        largest = false
        manager.call("ScanFolder", [id, path], result => {
            if (request !== id) return
            report = result
            scanning = false
            Qt.callLater(positionViewAtBeginning)
        }, error => {
            if (request !== id) return
            scanning = false
            manager.notify(error)
        })
    }

    function failure(error) {
        working = ""
        manager.notify(error)
    }

    function open(path, keepView = false) {
        if (busy) return
        working = "Reading folder…"
        manager.call("OpenScan", [request, path], result => {
            working = ""
            largest = keepView && largest && !!result.largest?.length
            report = result
            if (!keepView) Qt.callLater(positionViewAtBeginning)
        }, failure)
    }

    function moveToTrash(path, name, size) {
        const id = request
        manager.confirm("Move " + name + " to Trash?",
            path + " (" + F.bytes(size) + ") can be restored until you empty Trash.", () => {
                if (busy || request !== id) return
                working = "Moving " + name + " to Trash…"
                manager.call("TrashItem", [id, path], () => {
                    working = ""
                    manager.notify(name + " is in Trash. Empty Trash to free its space.")
                    open(report.path, true)
                    measureTrash()
                }, failure)
            })
    }

    function emptyTrash() {
        const amount = F.bytes(trash.bytes)
        manager.confirm("Empty Trash?", "All items in Trash will be permanently deleted, including " + amount + " on this computer.", () => {
            if (busy) return
            working = "Emptying Trash…"
            manager.call("EmptyTrash", [], () => {
                working = ""
                manager.notify("Trash is empty.")
                measureTrash()
            }, failure)
        })
    }

    Component.onCompleted: measureTrash()
    Component.onDestruction: cancel()
    Connections {
        target: manager
        function onEventReceived(name, data) {
            if (name === "scan" && data.id === root.request) root.progress = data
        }
    }
    Dialogs.FolderDialog {
        id: chooser
        title: "Choose a folder to scan"
        onAccepted: {
            const path = manager.localPath(selectedFolder)
            if (path) root.scan(path)
        }
    }

    clip: true
    reuseItems: true
    boundsBehavior: Flickable.StopAtBounds
    model: report ? (largest ? report.largest : report.items) : []
    ScrollRail { parent: root; anchors.right: parent.right; height: root.height; flickable: root }

    header: ColumnLayout {
        x: 24
        width: root.width - 48
        spacing: 12
        Flow {
            Layout.topMargin: 16
            Layout.fillWidth: true
            spacing: 8
            Action { text: "Scan home"; primary: true; enabled: !root.busy; onClicked: root.scan("") }
            Action { text: "Scan this computer"; enabled: !root.busy; onClicked: root.scan("/") }
            Action { text: "Choose folder"; enabled: !root.busy; onClicked: chooser.open() }
            Action {
                text: "Stop"
                visible: root.scanning
                onClicked: {
                    root.cancel()
                    manager.notify("The scan was stopped.")
                }
            }
        }
        BodyText {
            visible: root.busy
            text: root.working || (root.progress ? F.number(root.progress.files) + " files · "
                + F.bytes(root.progress.bytes) + " so far" : "Reading folders…")
        }
        BladeProgress { Layout.fillWidth: true; visible: root.busy; active: visible; indeterminate: true }
        Label {
            Layout.fillWidth: true
            visible: root.scanning && !!text
            text: root.progress?.path || ""
            typeRole: "detail"
            elide: Text.ElideMiddle
        }
        RowLayout {
            visible: !!root.trash?.items
            BodyText {
                text: root.trash ? "Trash · " + F.bytes(root.trash.bytes) + " in " + F.number(root.trash.items)
                    + (root.trash.items === 1 ? " item" : " items") : ""
            }
            Action { text: "Empty Trash"; danger: true; enabled: !root.busy; onClicked: root.emptyTrash() }
        }
        BodyText {
            visible: !root.report && !root.scanning
            muted: true
            text: "Scans read sizes only. They stay on this file system, count hard links once and leave snapshots out."
        }
        RowLayout {
            visible: !!root.report
            BodyText {
                text: root.report ? F.bytes(root.report.bytes) + " · " + F.number(root.report.files)
                    + " files · " + root.report.seconds.toFixed(1) + " s" : ""
            }
            Action { text: "Scan again"; enabled: !root.busy; onClicked: root.scan(root.report.root) }
        }
        Flow {
            id: pathBar
            Layout.fillWidth: true
            visible: !!root.report
            enabled: !root.busy
            spacing: 6
            Repeater {
                model: root.trail
                Plaque {
                    required property var modelData
                    required property int index
                    kind: index === root.trail.length - 1 ? "tonal" : "quiet"
                    small: true
                    width: Math.min(implicitWidth, pathBar.width)
                    text: modelData.name
                    onClicked: root.open(modelData.path)
                }
            }
        }
        Flow {
            Layout.fillWidth: true
            visible: !!root.report
            enabled: !root.busy
            spacing: 8
            Action {
                text: "Back"
                visible: root.trail.length > 1
                onClicked: root.open(root.trail[root.trail.length - 2].path)
            }
            Action { text: "Open in Files"; onClicked: manager.call("OpenFolder", [root.report.path]) }
            Segmented {
                visible: !!root.report?.largest?.length
                accessibleName: "Folder contents"
                model: ["Folders", "Largest files"]
                Binding on currentIndex { value: root.largest ? 1 : 0 }
                onActivated: index => root.largest = index === 1
            }
        }
        BodyText {
            visible: !!root.report?.volume && root.report.path === root.report.root
            muted: true
            text: !visible ? "" : "The volume reports " + F.bytes(root.report.volume) + " in use. "
                + (root.report.bytes > root.report.volume
                    ? "Compression and shared copies save space."
                    : "The rest includes snapshots, file system records and folders only an administrator can read.")
        }
        Item { implicitHeight: 4 }
    }

    delegate: ColumnLayout {
        id: row
        required property var modelData
        readonly property var entry: modelData
        readonly property string path: entry.path || root.join(root.report?.path || "", entry.name)
        readonly property string name: path.slice(path.lastIndexOf("/") + 1)
        readonly property string note: {
            const changed = "changed " + new Date(entry.modified).toLocaleDateString(Qt.locale(), Locale.ShortFormat)
            if (entry.path) return (path.slice(0, path.lastIndexOf("/")) || "/") + " · " + changed
            if (!entry.directory) return "File, " + changed
            return F.number(entry.files) + " files" + (entry.skipped ? " · " + F.number(entry.skipped) + " unreadable" : "")
        }

        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        width: root.width - 48
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            DataRow {
                title: row.name
                detail: row.note
                value: F.bytes(row.entry.bytes) + " · " + F.percent(100 * row.entry.bytes / Math.max(1, root.report?.bytes || 0))
                interactive: !!row.entry.directory && !root.busy
                onClicked: root.open(row.path)
            }
            Plaque { kind: "quiet"; small: true; text: "In use by"; onClicked: manager.navigate("files/" + row.path) }
            Plaque {
                kind: "dangerLine"
                small: true
                visible: !!row.entry.canTrash
                enabled: !root.busy
                text: "Trash"
                accessibleName: "Move " + row.name + " to Trash"
                onClicked: root.moveToTrash(row.path, row.name, row.entry.bytes)
            }
        }
        BladeMeter {
            Layout.fillWidth: true
            value: row.entry.bytes / Math.max(1, root.model?.[0]?.bytes || 0)
            Layout.preferredHeight: Lithic.style.size.hairline * 2
            Layout.bottomMargin: 6
            alertAt: 2
        }
    }

    footer: ColumnLayout {
        x: 24
        width: root.width - 48
        BodyText { visible: !!root.report && !root.count; text: "No readable files or folders here." }
        BodyText {
            visible: !!root.report && !root.largest && root.report.entries > root.count
            text: visible ? "Showing the largest " + root.count + " of " + F.number(root.report.entries) + " entries." : ""
            muted: true
        }
        BodyText {
            visible: !!root.report?.skipped
            text: visible ? F.number(root.report.skipped) + " files or folders could not be read by your account." : ""
            muted: true
        }
        Item { implicitHeight: 24 }
    }
}
