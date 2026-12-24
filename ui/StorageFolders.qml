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
        const steps = [{path: report.root, name: report.root === "/" ? Lithic.tr("This computer") : report.root}]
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
        working = Lithic.tr("Reading folder…")
        manager.call("OpenScan", [request, path], result => {
            working = ""
            largest = keepView && largest && !!result.largest?.length
            report = result
            if (!keepView) Qt.callLater(positionViewAtBeginning)
        }, failure)
    }

    function moveToTrash(path, name, size) {
        const id = request
        manager.confirm(Lithic.tr("Move %1 to Trash?").arg(name),
            Lithic.tr("%1 (%2) can be restored until you empty Trash.").arg(path).arg(F.bytes(size)), () => {
                if (busy || request !== id) return
                working = Lithic.tr("Moving %1 to Trash…").arg(name)
                manager.call("TrashItem", [id, path], () => {
                    working = ""
                    manager.notify(Lithic.tr("%1 is in Trash. Empty Trash to free its space.").arg(name))
                    open(report.path, true)
                    measureTrash()
                }, failure)
            })
    }

    function emptyTrash() {
        const amount = F.bytes(trash.bytes)
        manager.confirm(Lithic.tr("Empty Trash?"), Lithic.tr("All items in Trash will be permanently deleted, including %1 on this computer.").arg(amount), () => {
            if (busy) return
            working = Lithic.tr("Emptying Trash…")
            manager.call("EmptyTrash", [], () => {
                working = ""
                manager.notify(Lithic.tr("Trash is empty."))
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
        title: Lithic.tr("Choose a folder to scan")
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
                    title: Lithic.tr("Scan folders")
                    detail: !root.report && !root.scanning
                        ? Lithic.tr("Scans read sizes only. They stay on this file system, count hard links once and leave snapshots out.") : ""
                    Flow {
                        width: parent.width
                        spacing: root.space.s2
                        Action { text: Lithic.tr("Scan home"); glyph: "home"; enabled: !root.busy; onClicked: root.scan("") }
                        Action { text: Lithic.tr("This computer"); glyph: "computer"; enabled: !root.busy; onClicked: root.scan("/") }
                        Action { text: Lithic.tr("Choose folder"); glyph: "folder_open"; enabled: !root.busy; onClicked: chooser.open() }
                        Plaque {
                            kind: "quiet"
                            small: true
                            glyph: "stop"
                            text: Lithic.tr("Stop")
                            visible: root.scanning
                            onClicked: {
                                root.cancel()
                                manager.notify(Lithic.tr("The scan was stopped."))
                            }
                        }
                    }
                }
                SettingRow {
                    visible: !!root.trash?.items
                    width: parent.width
                    title: Lithic.tr("Trash")
                    detail: root.trash ? (root.trash.items === 1 ? Lithic.tr("%1 in %2 item") : Lithic.tr("%1 in %2 items"))
                        .arg(F.bytes(root.trash.bytes)).arg(F.number(root.trash.items)) : ""
                    Plaque {
                        text: Lithic.tr("Empty Trash")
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
            text: root.working || (root.progress ? Lithic.tr("%1 files · %2 so far").arg(F.number(root.progress.files))
                .arg(F.bytes(root.progress.bytes)) : Lithic.tr("Reading folders…"))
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
                text: root.report ? Lithic.tr("%1 · %2 files · %3 s").arg(F.bytes(root.report.bytes)).arg(F.number(root.report.files))
                    .arg(root.report.seconds.toFixed(1)) : ""
            }
            Plaque { kind: "quiet"; small: true; text: Lithic.tr("Scan again"); glyph: "refresh"; enabled: !root.busy; onClicked: root.scan(root.report.root) }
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
                text: Lithic.tr("Back")
                glyph: "arrow_back"
                visible: root.trail.length > 1
                onClicked: root.open(root.trail[root.trail.length - 2].path)
            }
            Plaque { kind: "quiet"; small: true; glyph: "open_in_new"; text: Lithic.tr("Open in Files"); onClicked: manager.call("OpenFolder", [root.report.path]) }
            Segmented {
                visible: !!root.report?.largest?.length
                accessibleName: Lithic.tr("Folder contents")
                model: [Lithic.tr("Folders"), Lithic.tr("Largest files")]
                Binding on currentIndex { value: root.largest ? 1 : 0 }
                onActivated: index => root.largest = index === 1
            }
        }
        BodyText {
            visible: !!root.report?.volume && root.report.path === root.report.root
            muted: true
            text: !visible ? "" : Lithic.tr("The volume reports %1 in use.").arg(F.bytes(root.report.volume)) + " "
                + (root.report.bytes > root.report.volume
                    ? Lithic.tr("Compression and shared copies save space.")
                    : Lithic.tr("The rest includes snapshots, file system records and folders only an administrator can read."))
        }
        GroupHeader {
            Layout.fillWidth: true
            title: root.largest ? Lithic.tr("Largest files") : Lithic.tr("Folder contents")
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
                        const changed = new Date(entry.modified).toLocaleDateString(Qt.locale(), Locale.ShortFormat)
                        if (entry.path) return Lithic.tr("%1 · changed %2").arg(path.slice(0, path.lastIndexOf("/")) || "/").arg(changed)
                        if (!entry.directory) return Lithic.tr("File, changed %1").arg(changed)
                        return entry.skipped ? Lithic.tr("%1 files · %2 unreadable").arg(F.number(entry.files)).arg(F.number(entry.skipped))
                            : Lithic.tr("%1 files").arg(F.number(entry.files))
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
                            text: Lithic.tr("In use by")
                            glyph: "search"
                            accessibleName: Lithic.tr("Find apps using %1").arg(row.name)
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
                            text: Lithic.tr("Trash")
                            accessibleName: Lithic.tr("Move %1 to Trash").arg(row.name)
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
        BodyText { visible: !!root.report && !root.rows.length; text: Lithic.tr("No readable files or folders here.") }
        BodyText {
            visible: !!root.report && !root.largest && root.report.entries > root.rows.length
            text: visible ? Lithic.tr("Showing the largest %1 of %2 entries.").arg(root.rows.length).arg(F.number(root.report.entries)) : ""
            muted: true
        }
        BodyText {
            visible: !!root.report?.skipped
            text: visible ? Lithic.tr("%1 files or folders could not be read by your account.").arg(F.number(root.report.skipped)) : ""
            muted: true
        }
        Item { implicitHeight: 24 }
    }
}
