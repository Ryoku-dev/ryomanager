import QtQuick
import QtQuick.Layouts
import Lithic

Item {
    id: page
    property bool busy: false
    property string error: ""
    property string scope: "user"
    property var services: []
    readonly property string query: filter.text.trim().toLowerCase()
    readonly property var rows: services.filter(s => (!failed.checked || s.active === "failed")
        && (!query || [s.description, s.unit, s.active, s.sub].join(" ").toLowerCase().includes(query)))

    function fail(reason) {
        busy = false
        error = reason
    }
    function refresh(next) {
        if (scope !== next) services = []
        scope = next
        error = ""
        busy = true
        manager.call("Services", [scope], result => {
            services = result || []
            busy = false
        }, fail)
    }
    function change(unit, action) {
        if (busy || scope !== "user") return
        manager.confirm(action + " service?", action + " " + unit
            + " for this account. Apps depending on it may be interrupted.", () => {
                busy = true
                manager.call("ManageService", [unit, action.toLowerCase()], () => refresh("user"), fail)
            })
    }

    Component.onCompleted: refresh("user")
    Shortcut { sequences: [StandardKey.Find]; onActivated: filter.forceActiveFocus() }
    ColumnLayout {
        anchors { fill: parent; margins: 24 }
        spacing: 12
        RowLayout {
            Layout.fillWidth: true
            Choice {
                options: ["User", "System"]
                enabled: !page.busy
                currentIndex: page.scope === "user" ? 0 : 1
                onSelected: index => page.refresh(index === 0 ? "user" : "system")
            }
            Field { id: filter; placeholderText: "Filter by unit or state" }
            Action { text: "Refresh"; enabled: !page.busy; onClicked: page.refresh(page.scope) }
        }
        RowLayout {
            Layout.fillWidth: true
            Toggle { id: failed; text: "Failed only" }
            Item { Layout.fillWidth: true }
            Label {
                inkRole: "fg2"
                text: page.rows.length + " services" + (page.scope === "system" ? "  ·  Read only" : "")
            }
        }
        BodyText { visible: !!page.error; color: Lithic.jasper; text: page.error }
        TaskList {
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: page.rows
            emptyMessage: page.busy ? "Reading services…" : "No matching services."
            delegate: RowPlane {
                id: row
                required property var modelData
                required property int index
                readonly property bool running: modelData.active === "active"
                width: ListView.view.width - 10
                height: description.implicitHeight + 20
                first: index === 0
                last: index === page.rows.length - 1
                acts: false
                RowLayout {
                    anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                    spacing: 8
                    ColumnLayout {
                        id: description
                        Layout.fillWidth: true
                        spacing: 2
                        Label {
                            Layout.fillWidth: true
                            text: row.modelData.description || row.modelData.unit
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                        }
                        Label {
                            Layout.fillWidth: true
                            typeRole: "detail"
                            text: row.modelData.unit
                            wrapMode: Text.Wrap
                        }
                        Label {
                            typeRole: "detail"
                            inkRole: row.modelData.active === "failed" ? "jasper" : row.running ? "jade" : "fg2"
                            text: row.modelData.active + " · " + row.modelData.sub
                        }
                    }
                    RowLayout {
                        visible: page.scope === "user"
                        enabled: !page.busy
                        Action {
                            text: row.running ? "Restart" : "Start"
                            onClicked: page.change(row.modelData.unit, text)
                        }
                        Action {
                            text: "Stop"
                            visible: row.running
                            onClicked: page.change(row.modelData.unit, text)
                        }
                    }
                }
            }
        }
    }
}
