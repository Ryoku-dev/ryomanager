import QtQuick
import QtQuick.Layouts
import Lithic

PageView {
    id: about
    property string version: ""
    property var status: null
    property bool busy: false
    property string message: ""
    function check(install) {
        busy = true
        message = install ? "Waiting for installation…" : "Checking for updates…"
        manager.call(install ? "Update" : "CheckUpdate", [], result => {
            busy = false
            status = result
            message = install ? "Reopen the installed app to use the update."
                : !result.installed ? "No installed Ryoku package found."
                : result.update ? "Version " + result.latest + " is available."
                : "The installed package is up to date."
        }, error => {
            busy = false
            message = error
        })
    }
    Component.onCompleted: {
        manager.call("Version", [], result => version = result)
        check(false)
    }

    RowLayout {
        Layout.fillWidth: true
        ColumnLayout {
            BodyText { typeRole: "title"; text: "RyoManager" }
            BodyText { text: "Manage what this computer runs, stores and connects to." }
            BodyText { muted: true; text: about.version + "   ·   Qt Quick   ·   GPL-3.0" }
        }
        Plate { about: true }
    }
    Panel {
        title: "Updates"
        DataRow {
            title: "Installed package"
            detail: about.status?.channel || "Ryoku repository"
            value: about.status?.version || "—"
        }
        BodyText { text: about.message }
        BodyText {
            visible: !!about.status?.installed && !about.status.packaged
            text: "This local build stays unchanged when you update the installed package."
            muted: true
        }
        Flow {
            Layout.fillWidth: true
            spacing: 10
            Action { text: "Check for updates"; enabled: !about.busy; onClicked: about.check(false) }
            Action {
                text: "Update"
                primary: true
                visible: !!about.status?.update
                enabled: !about.busy
                onClicked: about.check(true)
            }
            Action { text: "System updates"; onClicked: manager.call("OpenSettings", ["updates"]) }
        }
    }
    Panel {
        title: "History and privacy"
        BodyText { text: "While RyoManager runs, it can store readings, events and the busiest process names on this device for up to 30 days." }
        Action { text: "Manage recording"; onClicked: manager.navigate("history") }
    }
    Panel {
        title: "Ryoku commands"
        BodyText { text: "Use Super+K to find RyoManager commands. Reports omit file paths, window titles and command lines." }
        BodyText { muted: true; text: "ryoku-manager --help\nryoku agent search ryomanager" }
    }
}
