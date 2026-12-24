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
        message = install ? Lithic.tr("Waiting for installation…") : Lithic.tr("Checking for updates…")
        manager.call(install ? "Update" : "CheckUpdate", [], result => {
            busy = false
            status = result
            message = install ? Lithic.tr("Reopen the installed app to use the update.")
                : !result.installed ? Lithic.tr("No installed Ryoku package found.")
                : result.update ? Lithic.tr("Version %1 is available.").arg(result.latest)
                : Lithic.tr("The installed package is up to date.")
        }, error => {
            busy = false
            message = error
        })
    }
    Component.onCompleted: check(false)

    PageHeader {
        title: "RyoManager"
        lead: Lithic.tr("Manage what this computer runs, stores and connects to.")
        stateLine: Lithic.tr("Version %1").arg(manager.version)
        facts: [{label:Lithic.tr("Interface"), value:"Qt Quick"}, {label:Lithic.tr("License"), value:"GPL-3.0"}]
    }
    SectionTitle { text: Lithic.tr("Updates"); index: 1; total: 3 }
    Panel {
        spacingInside: 0
        SettingRow {
            Layout.fillWidth: true
            first: true
            title: Lithic.tr("Installed package")
            detail: about.status?.channel || Lithic.tr("Ryoku repository")
            Label { numeric: true; text: about.status?.version || "—" }
        }
        SettingRow {
            Layout.fillWidth: true
            title: Lithic.tr("RyoManager updates")
            detail: about.message
            Action {
                text: Lithic.tr("Check for updates")
                glyph: "refresh"
                kind: "quiet"
                enabled: !about.busy
                onClicked: about.check(false)
            }
            Action {
                text: Lithic.tr("Update")
                primary: true
                visible: !!about.status?.update
                enabled: !about.busy
                onClicked: about.check(true)
            }
        }
        SettingRow {
            Layout.fillWidth: true
            title: Lithic.tr("System updates")
            detail: about.status?.installed && !about.status.packaged
                ? Lithic.tr("Updating the installed package leaves this local build unchanged.") : Lithic.tr("Manage updates for the whole desktop.")
            Action {
                text: Lithic.tr("Open Settings")
                kind: "quiet"
                glyph: "open_in_new"
                onClicked: manager.call("OpenSettings", ["updates"])
            }
        }
    }
    SectionTitle { text: Lithic.tr("History and privacy"); index: 2; total: 3 }
    Panel {
        SettingRow {
            Layout.fillWidth: true
            first: true
            title: Lithic.tr("Local history")
            detail: Lithic.tr("While RyoManager runs, it can store readings, events and the busiest process names on this device for up to 30 days.")
            Action { text: Lithic.tr("Manage recording"); kind: "quiet"; glyph: "history"; onClicked: manager.navigate("history") }
        }
    }
    SectionTitle { text: Lithic.tr("Ryoku commands"); index: 3; total: 3 }
    Panel {
        BodyText { text: Lithic.tr("Use Super+K to find RyoManager commands. Reports omit file paths, window titles and command lines.") }
        Repeater {
            model: ["ryoku-manager --help", "ryoku agent search ryomanager"]
            SettingRow {
                id: command
                required property string modelData
                Layout.fillWidth: true
                title: modelData
                IconButton {
                    accessibleName: Lithic.tr("Copy %1").arg(command.modelData)
                    glyph: "content_copy"
                    onClicked: { manager.copy(command.modelData); manager.notify(Lithic.tr("Command copied")) }
                }
            }
        }
    }
}
