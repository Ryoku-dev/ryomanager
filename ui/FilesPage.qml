import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs as Dialogs
import Lithic

Item {
    id: page
    property var owners: []
    property string searched: ""
    property string error: ""
    property bool busy: false
    property int revision: 0

    function search(path) {
        if (!path) return
        const request = ++revision
        field.text = path
        owners = []
        searched = ""
        error = ""
        busy = true
        manager.call("FileUsers", [path], result => {
            if (request !== revision) return
            owners = result || []
            searched = path
            busy = false
        }, reason => {
            if (request !== revision) return
            error = reason
            busy = false
        })
    }

    function loadPath() { search(manager.subpage) }
    Component.onCompleted: Qt.callLater(loadPath)
    Connections {
        target: manager
        function onSubpageChanged() { Qt.callLater(page.loadPath) }
    }

    Dialogs.FileDialog {
        id: pickFile
        title: Lithic.tr("Find processes using a file")
        onAccepted: page.search(manager.localPath(selectedFile))
    }
    Dialogs.FolderDialog {
        id: pickFolder
        title: Lithic.tr("Find processes using a folder")
        onAccepted: page.search(manager.localPath(selectedFolder))
    }
    ColumnLayout {
        anchors { fill: parent; margins: 24; topMargin: 8; bottomMargin: page.height < 440 ? 8 : 24 }
        spacing: page.height < 440 ? LithicTokens.space.s2 : LithicTokens.space.s3
        TaskHeading { title: Lithic.tr("File or folder"); visible: page.height >= 440 || !page.searched }
        Slab {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            inset: page.height < 440 ? LithicTokens.space.s3 : LithicTokens.space.s4
            ColumnLayout {
                width: parent.width
                spacing: LithicTokens.space.s2
                RowLayout {
                    Layout.fillWidth: true
                    spacing: LithicTokens.space.s3
                    Field {
                        id: field
                        placeholderText: Lithic.tr("Enter an absolute path")
                        enabled: !page.busy
                        onAccepted: page.search(text)
                    }
                    Action {
                        primary: true
                        glyph: "search"
                        text: page.busy ? Lithic.tr("Looking…") : Lithic.tr("Find processes")
                        enabled: field.text.length > 0 && !page.busy
                        onClicked: page.search(field.text)
                    }
                }
                RowLayout {
                    enabled: !page.busy
                    spacing: LithicTokens.space.s2
                    Action { kind: "quiet"; text: Lithic.tr("Choose file"); glyph: "draft"; onClicked: pickFile.open() }
                    Action { kind: "quiet"; text: Lithic.tr("Choose folder"); glyph: "folder_open"; onClicked: pickFolder.open() }
                }
                BodyText { visible: !!page.error; color: Lithic.jasper; text: page.error; maximumLineCount: 2 }
            }
        }
        BodyText {
            muted: true
            text: page.height < 440 ? Lithic.tr("Only visible processes are listed. Files can stay mapped in memory.")
                : Lithic.tr("Only processes this account can inspect are shown. A file may still be mapped in memory.")
            typeRole: "detail"
        }
        TaskHeading {
            visible: !!page.searched || page.busy
            title: Lithic.tr("Processes")
            count: page.busy ? Lithic.tr("Looking…") : Lithic.tr("%1 visible").arg(page.owners.length)
        }
        BodyText {
            visible: !!page.searched && field.text !== page.searched
            text: page.searched
            maximumLineCount: 1
            elide: Text.ElideMiddle
            typeRole: "monoSm"
            muted: true
        }
        TaskTable {
            Layout.maximumHeight: Math.max(72, list.contentHeight) + inset * 2
            Layout.preferredHeight: Math.min(page.height, Layout.maximumHeight)
            visible: !!page.searched || page.busy
            TaskList {
                id: list
                anchors.fill: parent
                model: page.owners
                loading: !page.searched
                emptyMessage: page.searched ? Lithic.tr("No visible process has this path open.") : Lithic.tr("Checking processes…")
                delegate: SettingRow {
                    required property var modelData
                    required property int index
                    first: index === 0
                    last: index === list.count - 1
                    width: list.width - list.railWidth
                    title: modelData.name
                    detail: "PID " + modelData.pid
                    activatable: true
                    onActivated: manager.inspect(modelData.pid, modelData.startTime)
                    Plaque {
                        small: true
                        kind: "quiet"
                        text: Lithic.tr("Inspect")
                        glyph: "arrow_forward"
                        onClicked: manager.inspect(modelData.pid, modelData.startTime)
                    }
                }
            }
        }
        Item { visible: !!page.searched || page.busy; Layout.fillHeight: true; Layout.preferredHeight: 0 }
        Item {
            visible: !page.searched && !page.busy
            Layout.fillWidth: true
            Layout.fillHeight: true
            Empty {
                anchors.centerIn: parent
                visible: parent.height >= implicitHeight
                width: parent.width
                glyph: "folder_open"
                title: Lithic.tr("Find out what’s using a file")
                body: Lithic.tr("Choose a file or folder to see which processes have it open.")
            }
        }
    }
}
