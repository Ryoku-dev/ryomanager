import QtQuick
import QtQuick.Layouts
import Lithic

PageView {
    id: about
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
    Component.onCompleted: check(false)

    PageHeader {
        title: "RyoManager"
        lead: "Manage what this computer runs, stores and connects to."
        stateLine: "Version " + manager.version
        facts: [{label:"Interface", value:"Qt Quick"}, {label:"License", value:"GPL-3.0"}]
    }
    SectionTitle { text: "Updates"; index: 1; total: 3 }
    Panel {
        spacingInside: 0
        SettingRow {
            Layout.fillWidth: true
            first: true
            title: "Installed package"
            detail: about.status?.channel || "Ryoku repository"
            Label { numeric: true; text: about.status?.version || "—" }
        }
        SettingRow {
            Layout.fillWidth: true
            title: "RyoManager updates"
            detail: about.message
            Action {
                text: "Check for updates"
                glyph: "refresh"
                kind: "quiet"
                enabled: !about.busy
                onClicked: about.check(false)
            }
            Action {
                text: "Update"
                primary: true
                visible: !!about.status?.update
                enabled: !about.busy
                onClicked: about.check(true)
            }
        }
        SettingRow {
            Layout.fillWidth: true
            title: "System updates"
            detail: about.status?.installed && !about.status.packaged
                ? "Updating the installed package leaves this local build unchanged." : "Manage updates for the whole desktop."
            Action {
                text: "Open Settings"
                kind: "quiet"
                glyph: "open_in_new"
                onClicked: manager.call("OpenSettings", ["updates"])
            }
        }
    }
    SectionTitle { text: "History and privacy"; index: 2; total: 3 }
    Panel {
        SettingRow {
            Layout.fillWidth: true
            first: true
            title: "Local history"
            detail: "While RyoManager runs, it can store readings, events and the busiest process names on this device for up to 30 days."
            Action { text: "Manage recording"; kind: "quiet"; glyph: "history"; onClicked: manager.navigate("history") }
        }
    }
    SectionTitle { text: "Ryoku commands"; index: 3; total: 3 }
    Panel {
        BodyText { text: "Use Super+K to find RyoManager commands. Reports omit file paths, window titles and command lines." }
        Repeater {
            model: ["ryoku-manager --help", "ryoku agent search ryomanager"]
            SettingRow {
                id: command
                required property string modelData
                Layout.fillWidth: true
                title: modelData
                IconButton {
                    accessibleName: "Copy " + command.modelData
                    glyph: "content_copy"
                    onClicked: { manager.copy(command.modelData); manager.notify("Command copied") }
                }
            }
        }
    }
}
