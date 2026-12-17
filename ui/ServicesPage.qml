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
                manager.call("ManageService", [unit, action.toLowerCase()], () => {
                    manager.notify(unit + ({Start: " started.", Stop: " stopped.", Restart: " restarted."}[action] || "."))
                    refresh("user")
                }, fail)
            })
    }

    Component.onCompleted: refresh("user")
    Shortcut { sequences: [StandardKey.Find]; onActivated: filter.forceActiveFocus() }
    ColumnLayout {
        anchors { fill: parent; margins: 24; topMargin: 8; bottomMargin: page.height < 440 ? 8 : 24 }
        spacing: page.height < 440 ? LithicTokens.space.s2 : LithicTokens.space.s3
        RowLayout {
            Layout.fillWidth: true
            spacing: LithicTokens.space.s3
            Segmented {
                model: ["User", "System"]
                accessibleName: "Service scope"
                enabled: !page.busy
                currentIndex: page.scope === "user" ? 0 : 1
                onActivated: index => page.refresh(index === 0 ? "user" : "system")
            }
            Search {
                id: filter
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                accessibleName: "Filter services"
                placeholderText: width > 238 ? "Filter by unit or state" : "Filter services"
                shortcutHint: width > 315 ? "Ctrl F" : ""
                selectByMouse: true
            }
            Action {
                visible: page.width > 610
                text: "Refresh"
                glyph: "refresh"
                kind: "quiet"
                enabled: !page.busy
                onClicked: page.refresh(page.scope)
            }
            IconPlaque {
                visible: page.width <= 610
                glyph: "refresh"
                accessibleName: "Refresh services"
                kind: "quiet"
                enabled: !page.busy
                onClicked: page.refresh(page.scope)
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: LithicTokens.space.s3
            TaskHeading {
                // the title says read only at every width; in the count it was dropped below 590
                title: page.scope === "user" ? "User services" : "System services · Read only"
                count: String(page.rows.length)
            }
            Toggle { id: failed; text: "Failed only" }
        }
        BodyText { visible: !!page.error; color: Lithic.jasper; text: page.error }
        TaskTable {
            Layout.maximumHeight: Math.max(72, list.contentHeight) + inset * 2
            Layout.preferredHeight: Math.min(page.height, Layout.maximumHeight)
            TaskList {
                id: list
                anchors.fill: parent
                model: page.rows
                loading: page.busy
                emptyMessage: page.busy ? "Reading services…" : "No matching services."
                delegate: TaskRowPlane {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool running: modelData.active === "active"
                    readonly property bool narrow: width < 690
                    readonly property color stateInk: modelData.active === "failed" ? Lithic.jasper : running ? Lithic.jade : Lithic.fg2
                    readonly property string stateText: modelData.active + " · " + modelData.sub
                    width: list.width - list.railWidth
                    height: description.implicitHeight + LithicTokens.space.s4
                    first: index === 0
                    last: index === page.rows.length - 1
                    acts: false
                    RowLayout {
                        anchors { fill: parent; leftMargin: LithicTokens.space.s3; rightMargin: LithicTokens.space.s2 }
                        spacing: LithicTokens.space.s3
                        ColumnLayout {
                            id: description
                            Layout.fillWidth: true
                            spacing: Lithic.style.size.settingsDetailGap
                            Label {
                                Layout.fillWidth: true
                                typeRole: "row"
                                text: row.modelData.description || row.modelData.unit
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                            }
                            Label {
                                Layout.fillWidth: true
                                visible: !!row.modelData.description && row.modelData.description !== row.modelData.unit
                                typeRole: "detail"
                                text: row.modelData.unit
                                wrapMode: Text.Wrap
                            }
                            Label { visible: row.narrow; typeRole: "detail"; ink: row.stateInk; text: row.stateText }
                        }
                        Label {
                            visible: !row.narrow
                            typeRole: "detail"
                            Layout.preferredWidth: 152
                            text: row.stateText
                            ink: row.stateInk
                        }
                        RowLayout {
                            visible: page.scope === "user"
                            enabled: !page.busy
                            Layout.fillWidth: false
                            Layout.preferredWidth: row.narrow ? implicitWidth : 205
                            spacing: LithicTokens.space.s1
                            Item { Layout.fillWidth: true }
                            Action {
                                text: row.running ? "Restart" : "Start"
                                kind: "quiet"
                                glyph: row.narrow ? "" : row.running ? "restart_alt" : "play_arrow"
                                accessibleName: text + " " + row.modelData.unit
                                onClicked: page.change(row.modelData.unit, text)
                            }
                            Action {
                                text: "Stop"
                                kind: "quiet"
                                glyph: row.narrow ? "" : "stop"
                                visible: row.running
                                accessibleName: text + " " + row.modelData.unit
                                onClicked: page.change(row.modelData.unit, text)
                            }
                        }
                    }
                }
            }
        }
        Item { Layout.fillHeight: true; Layout.preferredHeight: 0 }
    }
}
