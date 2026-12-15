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
        title: "Find processes using a file"
        onAccepted: page.search(manager.localPath(selectedFile))
    }
    Dialogs.FolderDialog {
        id: pickFolder
        title: "Find processes using a folder"
        onAccepted: page.search(manager.localPath(selectedFolder))
    }
    ColumnLayout {
        anchors { fill: parent; margins: 24 }
        spacing: 14
        BodyText { text: "Find processes with a file open or working inside a folder." }
        RowLayout {
            Layout.fillWidth: true
            Field {
                id: field
                placeholderText: "Enter an absolute path"
                enabled: !page.busy
                onAccepted: page.search(text)
            }
            Action {
                primary: true
                text: page.busy ? "Looking…" : "Find processes"
                enabled: field.text.length > 0 && !page.busy
                onClicked: page.search(field.text)
            }
        }
        RowLayout {
            enabled: !page.busy
            Action { text: "Choose file"; onClicked: pickFile.open() }
            Action { text: "Choose folder"; onClicked: pickFolder.open() }
        }
        BodyText { visible: !!page.error; color: Lithic.jasper; text: page.error }
        BodyText {
            visible: !!page.searched
            text: page.owners.length + " visible  ·  " + page.searched
            maximumLineCount: 2
            elide: Text.ElideMiddle
        }
        TaskList {
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: page.owners
            emptyMessage: page.searched ? "No visible process has this path open." : ""
            delegate: DataRow {
                required property var modelData
                width: ListView.view.width - 10
                title: modelData.name
                detail: "PID " + modelData.pid
                value: "Inspect"
                interactive: true
                onClicked: manager.inspect(modelData.pid, modelData.startTime)
            }
        }
        BodyText {
            muted: true
            text: "Results are limited to processes this account can inspect. A file may still be mapped in memory."
        }
    }
}
