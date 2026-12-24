import QtQuick
import QtQuick.Layouts
import Lithic
import "Format.js" as F
import "Performance.js" as P

PageView {
    id: page
    readonly property var snapshot: manager.snapshot
    // Keep the outline delegates in place unless an adapter or drive actually changes.
    readonly property string inventory: snapshot ? JSON.stringify(P.resources(snapshot)) : "[]"
    readonly property var devices: JSON.parse(inventory)
    readonly property var outline: devices.map(device => ({key: device.id, name: device.label}))
    readonly property var selected: devices.find(r => r.id === manager.subpage) || devices[0]
    readonly property var display: selected ? P.describe(snapshot, manager.samples, selected, cpuMode) : null
    property var heldLeaders: null
    readonly property var leaders: heldLeaders || display?.leaders || []
    property int cpuMode: 0
    readonly property var icons: new Map()

    Waiting { Layout.fillWidth: true; active: !page.snapshot; text: Lithic.tr("Reading hardware counters…") }
    readonly property int visibleSections: 2 + (display?.fields.length ? 1 : 0) + (display?.rowTitle ? 1 : 0)
    readonly property string resourceName: selected?.label || ""
    onResourceNameChanged: contentY = 0

    SectionTitle {
        visible: !!page.display
        text: Lithic.tr("%1 activity").arg(page.resourceName)
        index: 1
        total: page.visibleSections
    }
    Panel {
        visible: !!page.display
        GridLayout {
            Layout.fillWidth: true
            columns: width < mode.implicitWidth + Lithic.style.size.settingsChoiceMin ? 1 : 2
            columnSpacing: LithicTokens.space.s4
            rowSpacing: LithicTokens.space.s2
            BodyText {
                text: page.display?.title || ""
                typeRole: "row"
                elide: Text.ElideNone
            }
            Segmented {
                id: mode
                visible: page.selected?.id === "cpu"
                model: [Lithic.tr("Overall"), Lithic.tr("User / kernel"), Lithic.tr("Logical CPUs")]
                accessibleName: Lithic.tr("Processor graph")
                Layout.fillWidth: parent.columns === 1
                Layout.minimumWidth: 0
                currentIndex: page.cpuMode
                onActivated: index => page.cpuMode = index
            }
        }
        // Use stable integer models throughout. A new snapshot updates readings
        // in place without reconstructing charts or stealing keyboard focus.
        GridLayout {
            id: plots
            Layout.fillWidth: true
            readonly property bool cores: page.selected?.id === "cpu" && page.cpuMode === 2
            readonly property int count: page.display?.graphs.length || 0
            columns: cores ? Math.max(1, Math.floor(width / 224)) : count < 2 || width < 500 ? 1 : 2
            columnSpacing: LithicTokens.space.s5
            rowSpacing: LithicTokens.space.s4
            uniformCellWidths: true
            Repeater {
                model: plots.count
                ColumnLayout {
                    required property int index
                    readonly property var graph: page.display?.graphs[index]
                    Layout.columnSpan: plots.count === 3 && index === 0 && !plots.cores ? plots.columns : 1
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    readonly property bool primaryGraph: !plots.cores && (plots.count === 1 || (plots.count === 3 && index === 0))
                    spacing: LithicTokens.space.s2
                    RowLayout {
                        Layout.fillWidth: true
                        BodyText {
                            muted: true
                            typeRole: plots.cores ? "detail" : "body"
                            text: graph?.label || ""
                        }
                        Label {
                            typeRole: plots.cores ? "row" : primaryGraph ? "sentence" : "section"
                            numeric: true
                            text: graph?.value || ""
                        }
                    }
                    Chart {
                        values: graph?.series || []
                        ceiling: graph?.max || 0
                        Layout.preferredHeight: plots.cores ? 64 : primaryGraph ? Math.min(246, Math.max(140, width * 0.23)) : 124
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
                spacing: LithicTokens.space.s4
                Repeater {
                    model: 3
                    ColumnLayout {
                        required property int index
                        readonly property var m: page.snapshot?.memory
                        readonly property real size: !m ? 0 : [m.used, Math.max(0, m.available - m.free), m.free][index]
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        BodyText { muted: true; text: [Lithic.tr("In use"), Lithic.tr("Reclaimable"), Lithic.tr("Free")][index] }
                        BladeMeter {
                            Layout.fillWidth: true
                            value: m?.total ? size / m.total : 0
                            alertAt: index === 0 ? 0.9 : 2
                            bladeInk: Lithic.goldInk
                        }
                        BodyText { typeRole: "row"; numeric: true; text: F.bytes(size) }
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            visible: !!page.display?.graphs.length
            BodyText {
                muted: true
                typeRole: "detail"
                numeric: true
                readonly property real span: (page.snapshot?.timestampMs || 0) - (manager.samples[0]?.timestampMs || 0)
                text: span > 0 ? Lithic.tr("%1 ago").arg(F.duration(span / 1000)) : Lithic.tr("First sample")
            }
            Label {
                typeRole: "detail"
                numeric: true
                text: Lithic.tr("%1 samples · %2 s interval").arg(manager.samples.length).arg(((page.snapshot?.sampleMs || 0) / 1000).toFixed(1))
            }
            BodyText {
                muted: true
                typeRole: "detail"
                horizontalAlignment: Text.AlignRight
                text: Lithic.tr("Now")
            }
        }
        BodyText { visible: !!text; typeRole: "detail"; muted: true; text: page.display?.note || "" }
    }
    SectionTitle {
        visible: !!page.display?.fields.length
        text: Lithic.tr("Details")
        index: 2
        total: page.visibleSections
    }
    Panel {
        visible: !!page.display?.fields.length
        GridLayout {
            Layout.fillWidth: true
            columns: Math.max(2, Math.min(4, Math.floor(width / 210)))
            columnSpacing: LithicTokens.space.s5
            rowSpacing: LithicTokens.space.s4
            uniformCellWidths: true
            Repeater {
                model: page.display?.fields.length || 0
                ColumnLayout {
                    required property int index
                    readonly property var field: page.display?.fields[index]
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.alignment: Qt.AlignTop
                    spacing: Lithic.style.size.settingsDetailGap
                    BodyText { typeRole: "detail"; muted: true; text: field?.label || "" }
                    BodyText { typeRole: "row"; numeric: true; text: field?.value || "" }
                }
            }
        }
    }
    SectionTitle {
        visible: !!page.display?.rowTitle
        text: page.display?.rowTitle || ""
        index: page.visibleSections - 1
        total: page.visibleSections
    }
    Panel {
        visible: !!page.display?.rowTitle
        rows: true
        Repeater {
            model: page.display?.rows.length || 0
            DataRow {
                required property int index
                readonly property var row: page.display?.rows[index]
                first: index === 0
                last: index === (page.display?.rows.length ?? 0) - 1
                title: row?.title || ""
                detail: row?.detail || ""
                value: row?.value || ""
            }
        }
        BodyText {
            visible: !page.display?.rows.length
            text: page.selected?.id === "thermals" ? Lithic.tr("No supported temperature sensors.") : Lithic.tr("No mounted volumes.")
            muted: true
        }
    }
    SectionTitle {
        visible: !!page.display
        text: page.selected?.id === "energy" ? Lithic.tr("Energy impact") : Lithic.tr("Top process groups")
        index: page.visibleSections
        total: page.visibleSections
    }
    Panel {
        visible: !!page.display
        rows: true
        // held while the pointer is over the list, so a row does not swap places under a click
        HoverHandler { onHoveredChanged: page.heldLeaders = hovered ? page.display?.leaders || null : null }
        Repeater {
            model: page.leaders.length
            DataRow {
                required property int index
                readonly property var leader: page.leaders[index]
                first: index === 0
                last: index === page.leaders.length - 1
                title: leader?.group.name || ""
                detail: leader?.group.subtitle || ""
                value: leader?.value || ""
                interactive: true
                onClicked: if (leader) manager.openGroup(leader.group.key)
                leading: ProcessIcon {
                    width: 24
                    height: 24
                    group: leader?.group
                    cache: page.icons
                }
            }
        }
        BodyText {
            visible: !page.display?.leaders.length
            muted: true
            text: page.display?.why || Lithic.tr("No per-process readings available.")
        }
    }
}
