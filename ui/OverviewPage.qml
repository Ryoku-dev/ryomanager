import QtQuick
import QtQuick.Layouts
import Lithic
import "Format.js" as F

PageView {
    id: overview
    readonly property var live: manager.snapshot
    readonly property var gpu: live?.gpus?.[0]
    readonly property var network: live?.networks?.find(n => n.state === "up" && !["virtual", "loopback"].includes(n.kind))
    readonly property var busiest: (live?.groups || []).slice().sort((a, b) => b.cpu - a.cpu).slice(0, 5)

    RowLayout {
        Layout.fillWidth: true
        spacing: 20
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 7
            BodyText { typeRole: "title"; text: overview.live?.system.hostname || "This computer" }
            BodyText { text: overview.live?.system.os || "Collecting system information…" }
            BodyText {
                visible: !!overview.live
                text: overview.live?.system.cpuModel || ""
                muted: true
            }
            BodyText {
                visible: !!text
                text: (overview.live?.gpus || []).map(g => g.name).join(", ")
                muted: true
            }
            BodyText {
                visible: !!overview.live
                muted: true
                text: "Kernel " + (overview.live?.system.kernel || "") + "   ·   Up for " + F.duration(overview.live?.cpu.uptimeSeconds)
            }
        }
        Plate {}
    }

    component Meter: Panel {
        id: meter
        required property string target
        required property string reading
        required property string detail
        required property var series
        property real limit: 100
        Layout.preferredWidth: 1
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: title + ", " + reading
        Accessible.onPressAction: open()
        function open() { manager.navigate("performance/" + target) }
        Keys.onReturnPressed: open()
        Keys.onSpacePressed: open()
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: meter.open() }
        Label {
            Layout.fillWidth: true
            text: meter.reading
            typeRole: "title"
            numeric: true
            color: hover.hovered || meter.activeFocus ? Lithic.goldInk : Lithic.fg
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 14
        }
        Chart { values: meter.series; ceiling: meter.limit; implicitHeight: 44 }
        Label { Layout.fillWidth: true; text: meter.detail; typeRole: "detail" }
    }
    GridLayout {
        Layout.fillWidth: true
        columns: width >= 850 && (overview.gpu || overview.network) ? 2 + (overview.gpu ? 1 : 0) + (overview.network ? 1 : 0) : 2
        columnSpacing: 12
        rowSpacing: 12
        Meter {
            title: "Processor"
            target: "cpu"
            reading: F.percent(overview.live?.cpu.usage)
            detail: (overview.live?.cpu.logicalCpus || 0) + " logical processors"
            series: manager.samples.map(s => s.cpu.usage)
        }
        Meter {
            title: "Memory"
            target: "memory"
            reading: F.percent(100 * overview.live?.memory.used / overview.live?.memory.total)
            detail: F.bytes(overview.live?.memory.used) + " / " + F.bytes(overview.live?.memory.total)
            series: manager.samples.map(s => 100 * s.memory.used / s.memory.total)
        }
        Meter {
            visible: !!overview.gpu
            title: "Graphics"
            target: "gpu:" + overview.gpu?.index
            reading: F.percent(overview.gpu?.usage)
            detail: overview.gpu?.temperature != null ? Math.round(overview.gpu.temperature) + " °C" : overview.gpu?.name || ""
            series: manager.samples.map(s => s.gpus?.find(g => g.index === overview.gpu?.index)?.usage)
        }
        Meter {
            visible: !!overview.network
            title: "Network"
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

    Panel {
        RowLayout {
            Layout.fillWidth: true
            ColumnLayout {
                BodyText { typeRole: "group"; text: "Highest CPU usage" }
                BodyText {
                    typeRole: "detail"
                    text: F.number(overview.live?.processCount) + " processes   ·   " + F.number(overview.live?.cpu.threads) + " threads"
                }
            }
            Action { text: "History"; onClicked: manager.navigate("history") }
            Action { text: "All processes"; onClicked: manager.navigate("processes") }
        }
        Repeater {
            model: overview.busiest.length
            DataRow {
                required property int index
                readonly property var task: overview.busiest[index]
                title: task?.name || ""
                value: F.percent(task?.cpu)
                interactive: true
                onClicked: if (task) manager.openGroup(task.key)
            }
        }
    }
}
