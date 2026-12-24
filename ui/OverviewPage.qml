import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import Lithic
import "Format.js" as F
import "Performance.js" as P

PageView {
    id: overview
    readonly property var live: manager.snapshot
    readonly property var gpu: live?.gpus?.[0]
    readonly property var network: live?.networks?.find(n => P.online(n) && !P.virtual(n))
    readonly property var icons: new Map()
    readonly property var ranked: (live?.groups || []).slice().sort((a, b) => b.cpu - a.cpu || b.memory - a.memory).slice(0, 5)
    // held while the pointer is over the list, so a row does not swap places under a click
    property var heldBusiest: null
    readonly property var busiest: heldBusiest || ranked
    sectionItems: [{name: usageHeading.text, item: usageHeading}, {name: tasks.text, item: tasks}]

    PageHeader {
        title: Lithic.tr(manager.page.name)
        lead: overview.live ? [overview.live.system.hostname, overview.live.system.os].filter(Boolean).join("   ·   ")
                            : Lithic.tr("Reading system information…")
        stateLine: [overview.live?.system.cpuModel, ...(overview.live?.gpus || []).map(g => g.name)].filter(Boolean).join("   ·   ")
        facts: !overview.live ? [] : [
            {label:Lithic.tr("Kernel"), value: overview.live.system.kernel},
            {label:Lithic.tr("Uptime"), value: F.duration(overview.live.cpu.uptimeSeconds), lit:true},
            {label:Lithic.tr("Threads"), value: F.number(overview.live.cpu.threads)}
        ]
    }

    SectionTitle { id: usageHeading; text: Lithic.tr("Live usage"); index: 1; total: 2 }
    component Meter: T.AbstractButton {
        id: meter
        required property string target
        required property string glyph
        required property string reading
        required property string detail
        required property var series
        property real limit: 100
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 1
        implicitHeight: contents.implicitHeight + 2 * padding
        padding: Lithic.style.size.slabInset
        focusPolicy: Qt.TabFocus
        hoverEnabled: true
        Accessible.name: text + ", " + reading + ", " + detail
        onClicked: manager.navigate("performance/" + target)
        Keys.onReturnPressed: clicked()
        background: Slab {
            CutRect {
                anchors.fill: parent
                anchors.margins: -meter.padding
                part: "card"
                pressSource: meter
                fill: meter.down ? manager.tone.press : manager.tone.hover
                opacity: meter.hovered || meter.visualFocus ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: manager.tone.quick } }
            }
            FocusRing {
                anchors.fill: parent
                anchors.margins: -meter.padding
                part: "card"
                keyboardFocusVisible: meter.visualFocus
            }
        }
        contentItem: ColumnLayout {
            id: contents
            spacing: LithicTokens.space.s2
            RowLayout {
                Layout.fillWidth: true
                spacing: LithicTokens.space.s2
                Glyph { name: meter.glyph; size: 18; ink: Lithic.fg2 }
                Label { Layout.fillWidth: true; text: meter.text; typeRole: "row" }
                Glyph { name: "chevron_right"; size: 18; ink: meter.hovered ? Lithic.fg : Lithic.fg3 }
            }
            Label {
                Layout.fillWidth: true
                text: meter.reading
                typeRole: "sentence"
                numeric: true
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 16
            }
            Chart {
                values: meter.series
                ceiling: meter.limit
                Layout.preferredHeight: Math.max(58, Math.min(108, overview.height * 0.105))
            }
            Label {
                Layout.fillWidth: true
                text: meter.detail
                typeRole: "detail"
                numeric: true
                // a translated processor count takes a second line; long device names stay elided
                wrapMode: meter.target === "cpu" ? Text.Wrap : Text.NoWrap
            }
        }
    }
    GridLayout {
        Layout.fillWidth: true
        columns: overview.width >= 920 ? 2 + (overview.gpu ? 1 : 0) + (overview.network ? 1 : 0) : 2
        columnSpacing: LithicTokens.space.s3
        rowSpacing: LithicTokens.space.s3
        Meter {
            text: Lithic.tr("Processor")
            glyph: "memory"
            target: "cpu"
            reading: F.percent(overview.live?.cpu.usage)
            detail: overview.live ? Lithic.tr("%1 logical processors").arg(overview.live.cpu.logicalCpus) : "—"
            series: manager.samples.map(s => s.cpu.usage)
        }
        Meter {
            text: Lithic.tr("Memory")
            glyph: "memory_alt"
            target: "memory"
            reading: F.percent(100 * overview.live?.memory.used / overview.live?.memory.total)
            detail: F.bytes(overview.live?.memory.used) + " / " + F.bytes(overview.live?.memory.total)
            series: manager.samples.map(s => 100 * s.memory.used / s.memory.total)
        }
        Meter {
            visible: !!overview.gpu
            text: Lithic.tr("Graphics")
            glyph: "developer_board"
            target: "gpu:" + overview.gpu?.index
            reading: F.percent(overview.gpu?.usage)
            detail: [overview.gpu?.name, P.degrees(overview.gpu?.temperature)].filter(Boolean).join(" · ")
            series: manager.samples.map(s => s.gpus?.find(g => g.index === overview.gpu?.index)?.usage)
        }
        Meter {
            visible: !!overview.network
            text: Lithic.tr("Network")
            glyph: "lan"
            target: "network:" + overview.network?.name
            reading: F.rate(overview.network?.rxRate + overview.network?.txRate)
            detail: overview.network?.name || ""
            limit: 0
            series: manager.samples.map(s => {
                const net = s.networks?.find(n => n.name === overview.network?.name)
                return net ? net.rxRate + net.txRate : null
            })
        }
    }

    SectionTitle { id: tasks; text: Lithic.tr("Highest CPU usage"); index: 2; total: 2 }
    Panel {
        spacingInside: Lithic.style.size.settingsRowGap
        HoverHandler { onHoveredChanged: overview.heldBusiest = hovered ? overview.ranked : null }
        Waiting {
            Layout.fillWidth: true
            active: !overview.busiest.length
            text: Lithic.tr("Reading processes…")
        }
        Repeater {
            model: overview.busiest.length
            delegate: T.AbstractButton {
                id: line
                required property int index
                readonly property var task: overview.busiest[index]
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                implicitHeight: Math.max(44, Lithic.style.size.factsRowHeight)
                hoverEnabled: true
                focusPolicy: Qt.TabFocus
                leftPadding: LithicTokens.space.s2
                rightPadding: leftPadding
                Accessible.name: Lithic.tr("%1, CPU %2, memory %3").arg(task?.name || "").arg(F.percent(task?.cpu)).arg(F.bytes(task?.memory))
                Keys.onReturnPressed: clicked()
                onClicked: if (task) manager.openGroup(task.key)
                background: TaskRowPlane {
                    first: line.index === 0
                    last: line.index === overview.busiest.length - 1
                    held: line.down
                    hovered: line.hovered
                    focused: line.visualFocus
                }
                contentItem: RowLayout {
                    spacing: LithicTokens.space.s3
                    ProcessIcon {
                        group: line.task
                        cache: overview.icons
                        Layout.preferredWidth: 23
                        Layout.preferredHeight: 23
                    }
                    Label { Layout.fillWidth: true; text: line.task?.name || ""; typeRole: "row" }
                    Label {
                        Layout.preferredWidth: 108
                        horizontalAlignment: Text.AlignRight
                        text: F.bytes(line.task?.memory)
                        typeRole: "detail"
                        numeric: true
                    }
                    Rectangle {
                        visible: overview.width > 630
                        Layout.leftMargin: 16
                        Layout.preferredWidth: Math.min(240, overview.width * 0.18)
                        implicitHeight: 4
                        color: manager.tone.guide
                        Rectangle {
                            height: parent.height
                            width: parent.width * Math.min(1, (line.task?.cpu || 0) / 100)
                            color: Lithic.goldInk
                        }
                    }
                    Label {
                        Layout.preferredWidth: 74
                        horizontalAlignment: Text.AlignRight
                        text: F.percent(line.task?.cpu)
                        numeric: true
                        typeRole: "row"
                    }
                    Glyph { name: "chevron_right"; size: 18; ink: Lithic.fg3 }
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        BodyText {
            muted: true
            typeRole: "detail"
            text: Lithic.tr("%1 processes").arg(F.number(overview.live?.processCount))
        }
        Action { text: Lithic.tr("History"); glyph: "history"; kind: "quiet"; onClicked: manager.navigate("history") }
        Action { text: Lithic.tr("All processes"); glyph: "arrow_forward"; onClicked: manager.navigate("processes") }
    }
}
