import QtQuick
import QtQuick.Layouts
import Lithic
import "Format.js" as F
import "Performance.js" as P

PageView {
    id: page
    readonly property var snapshot: manager.snapshot
    readonly property var devices: snapshot ? P.resources(snapshot) : []
    readonly property var selected: devices.find(r => r.id === manager.subpage) || devices[0]
    readonly property var display: selected ? P.describe(snapshot, manager.samples, selected, cpuMode) : null
    property int cpuMode: 0
    readonly property var icons: new Map()

    BodyText { visible: !page.snapshot; muted: true; text: "Reading hardware counters…" }
    Flow {
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: page.devices.length
            Action {
                required property int index
                readonly property var resource: page.devices[index]
                text: resource?.label || ""
                primary: page.selected?.id === resource?.id
                onClicked: manager.navigate("performance/" + resource.id)
            }
        }
    }
    Panel {
        visible: !!page.display
        title: page.display?.title || ""
        Segmented {
            Layout.fillWidth: true
            visible: page.selected?.id === "cpu"
            model: ["Overall", "User / kernel", "Logical CPUs"]
            accessibleName: "Processor graph"
            currentIndex: page.cpuMode
            onActivated: index => page.cpuMode = index
        }
        // Use stable integer models throughout. A new snapshot updates readings
        // in place without reconstructing charts or stealing keyboard focus.
        GridLayout {
            id: plots
            Layout.fillWidth: true
            readonly property bool cores: page.selected?.id === "cpu" && page.cpuMode === 2
            readonly property int count: page.display?.graphs.length || 0
            columns: cores ? Math.max(1, Math.floor(width / 224)) : count < 2 || width < 500 ? 1 : 2
            columnSpacing: 16
            rowSpacing: 12
            uniformCellWidths: true
            Repeater {
                model: plots.count
                ColumnLayout {
                    required property int index
                    readonly property var graph: page.display?.graphs[index]
                    Layout.columnSpan: plots.count === 3 && index === 0 && !plots.cores ? plots.columns : 1
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    spacing: 4
                    RowLayout {
                        Layout.fillWidth: true
                        BodyText { muted: true; text: graph?.label || "" }
                        Label { numeric: true; text: graph?.value || "" }
                    }
                    Chart {
                        values: graph?.series || []
                        ceiling: graph?.max || 0
                        Layout.preferredHeight: plots.cores ? 54 : plots.count > 2 && (plots.count !== 3 || index > 0) ? 90 : 130
                        Accessible.name: graph?.label || ""
                    }
                }
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            visible: page.selected?.id === "memory"
            readonly property var memory: page.snapshot?.memory
            RowLayout {
                Layout.fillWidth: true
                Repeater {
                    model: 3
                    ColumnLayout {
                        required property int index
                        readonly property var m: page.snapshot?.memory
                        readonly property real size: !m ? 0 : [m.used, Math.max(0, m.available - m.free), m.free][index]
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        BodyText { muted: true; text: ["In use", "Reclaimable", "Free"][index] }
                        BladeMeter {
                            Layout.fillWidth: true
                            value: m?.total ? size / m.total : 0
                            alertAt: index === 0 ? 0.9 : 2
                            bladeInk: Lithic.goldInk
                        }
                        BodyText { text: F.bytes(size) }
                    }
                }
            }
            BladeMeter {
                Layout.fillWidth: true
                visible: parent.memory?.swapTotal > 0
                value: visible ? parent.memory.swapUsed / parent.memory.swapTotal : 0
                Accessible.name: "Swap in use"
            }
        }
        BodyText { visible: !!text; muted: true; text: page.display?.note || "" }
        BodyText {
            visible: !!page.display?.graphs.length
            muted: true
            text: manager.samples.length + " / 60 samples · " + ((page.snapshot?.sampleMs || 0) / 1000).toFixed(1)
                + " s per sample"
        }
    }
    Panel {
        title: "Details"
        visible: !!page.display?.fields.length
        GridLayout {
            Layout.fillWidth: true
            columns: Math.max(1, Math.floor(width / 195))
            columnSpacing: 18
            rowSpacing: 14
            uniformCellWidths: true
            Repeater {
                model: page.display?.fields.length || 0
                ColumnLayout {
                    required property int index
                    readonly property var field: page.display?.fields[index]
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.alignment: Qt.AlignTop
                    spacing: 2
                    BodyText { muted: true; text: field?.label || "" }
                    BodyText { text: field?.value || "" }
                }
            }
        }
    }
    Panel {
        visible: !!page.display?.rowTitle
        title: page.display?.rowTitle || ""
        Repeater {
            model: page.display?.rows.length || 0
            DataRow {
                required property int index
                readonly property var row: page.display?.rows[index]
                title: row?.title || ""
                detail: row?.detail || ""
                value: row?.value || ""
            }
        }
        BodyText {
            visible: !page.display?.rows.length
            text: page.selected?.id === "thermals" ? "No supported temperature sensors." : "No mounted volumes."
            muted: true
        }
    }
    Panel {
        visible: !!page.display
        title: page.selected?.id === "energy" ? "Energy impact" : "Top process groups"
        Repeater {
            model: page.display?.leaders.length || 0
            RowLayout {
                required property int index
                readonly property var leader: page.display?.leaders[index]
                Layout.fillWidth: true
                spacing: 12
                ProcessIcon {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    group: leader?.group
                    cache: page.icons
                }
                DataRow {
                    title: leader?.group.name || ""
                    detail: leader?.group.subtitle || ""
                    value: leader?.value || ""
                    interactive: true
                    onClicked: if (leader) manager.openGroup(leader.group.key)
                }
            }
        }
        BodyText {
            visible: !page.display?.leaders.length
            muted: true
            text: page.display?.why || "No per-process readings available."
        }
    }
}
