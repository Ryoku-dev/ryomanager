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
    readonly property var rows: report ? (largest ? report.largest : report.items) : []
    readonly property int chunk: 16
    readonly property var space: LithicTokens.space
    model: Math.ceil(rows.length / chunk)
    spacing: space.s3
    ScrollRail { parent: root; anchors.right: parent.right; height: root.height; flickable: root }

    header: ColumnLayout {
        x: 24
        width: root.width - 48
        spacing: root.space.s3
        Slab {
            Layout.fillWidth: true
            Layout.topMargin: root.space.s4
            Column {
                width: parent.width
                SettingRow {
                    width: parent.width
                    stacked: true
                    first: true
                    title: "Scan folders"
                    detail: !root.report && !root.scanning
                        ? "Scans read sizes only. They stay on this file system, count hard links once and leave snapshots out." : ""
                    Flow {
                        width: parent.width
                        spacing: root.space.s2
                        Action { text: "Scan home"; glyph: "home"; enabled: !root.busy; onClicked: root.scan("") }
                        Action { text: "This computer"; glyph: "computer"; enabled: !root.busy; onClicked: root.scan("/") }
                        Action { text: "Choose folder"; glyph: "folder_open"; enabled: !root.busy; onClicked: chooser.open() }
                        Plaque {
                            kind: "quiet"
                            small: true
                            glyph: "stop"
                            text: "Stop"
                            visible: root.scanning
                            onClicked: {
                                root.cancel()
                                manager.notify("The scan was stopped.")
                            }
                        }
                    }
                }
                SettingRow {
                    visible: !!root.trash?.items
                    width: parent.width
                    title: "Trash"
                    detail: root.trash ? F.bytes(root.trash.bytes) + " in " + F.number(root.trash.items)
                        + (root.trash.items === 1 ? " item" : " items") : ""
                    Plaque {
                        text: "Empty Trash"
                        glyph: "delete"
                        enabled: !root.busy
                        kind: "quiet"
                        small: true
                        onClicked: root.emptyTrash()
                    }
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
            visible: !!root.report
            BodyText {
                text: root.report ? F.bytes(root.report.bytes) + " · " + F.number(root.report.files)
                    + " files · " + root.report.seconds.toFixed(1) + " s" : ""
            }
            Plaque { kind: "quiet"; small: true; text: "Scan again"; glyph: "refresh"; enabled: !root.busy; onClicked: root.scan(root.report.root) }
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
                glyph: "arrow_back"
                visible: root.trail.length > 1
                onClicked: root.open(root.trail[root.trail.length - 2].path)
            }
            Plaque { kind: "quiet"; small: true; glyph: "open_in_new"; text: "Open in Files"; onClicked: manager.call("OpenFolder", [root.report.path]) }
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
        GroupHeader {
            Layout.fillWidth: true
            title: root.largest ? "Largest files" : "Folder contents"
            count: root.rows.length
        }
    }

    delegate: Slab {
        id: slab
        required property int index
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        width: root.width - 48
        Column {
            width: parent.width
            Repeater {
                model: root.rows.slice(slab.index * root.chunk, (slab.index + 1) * root.chunk)
                SettingRow {
                    id: row
                    required property int index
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
                    width: parent.width
                    first: index === 0
                    title: name + (entry.directory ? "  ›" : "")
                    Accessible.name: name
                    detail: note + "\n" + F.bytes(entry.bytes) + " · " + F.percent(100 * entry.bytes / Math.max(1, root.report?.bytes || 0))
                    activatable: !!entry.directory && !root.busy
                    onActivated: root.open(path)
                    BladeMeter {
                        visible: row.width >= 670
                        width: row.width / 5
                        anchors.verticalCenter: parent.verticalCenter
                        value: row.entry.bytes / Math.max(1, root.rows[0]?.bytes || 0)
                        alertAt: 2
                    }
                    Grid {
                        columns: row.width < 510 ? 1 : 2
                        spacing: root.space.s1
                        Plaque {
                            kind: "quiet"
                            small: true
                            text: "In use by"
                            glyph: "search"
                            accessibleName: "Find apps using " + row.name
                            onClicked: manager.navigate("files/" + row.path)
                        }
                        Plaque {
                            // Reserve the same column for protected directories on wide screens.
                            kind: "quiet"
                            small: true
                            visible: row.width >= 670 || !!row.entry.canTrash
                            opacity: row.entry.canTrash ? 1 : 0
                            Accessible.ignored: !row.entry.canTrash
                            enabled: !!row.entry.canTrash && !root.busy
                            glyph: "delete"
                            text: "Trash"
                            accessibleName: "Move " + row.name + " to Trash"
                            onClicked: root.moveToTrash(row.path, row.name, row.entry.bytes)
                        }
                    }
                }
            }
        }
    }

    footer: ColumnLayout {
        x: 24
        width: root.width - 48
        Item { implicitHeight: root.space.s2 }
        BodyText { visible: !!root.report && !root.rows.length; text: "No readable files or folders here." }
        BodyText {
            visible: !!root.report && !root.largest && root.report.entries > root.rows.length
            text: visible ? "Showing the largest " + root.rows.length + " of " + F.number(root.report.entries) + " entries." : ""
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
