import QtQuick
import QtQuick.Layouts
import Lithic

// A recording can contain gaps and irregularly spaced peaks. Keep the x axis
// proportional to elapsed time, including the gaps, when drawing and seeking.
Item {
    id: plot
    required property var points
    required property string metric
    required property real duration
    required property real selected
    signal seek(real timestamp)

    readonly property real first: points[0]?.time || 0
    readonly property real last: points[points.length - 1]?.time || 0
    readonly property bool available: points.some(p => p[metric] != null)
    readonly property real ceiling: ["memory", "cpu", "gpu", "battery"].includes(metric) ? 100
                                    : points.reduce((m, p) => Math.max(m, p[metric] || 0), 1)
    readonly property int cursor: nearest(selected)
    Layout.fillWidth: true
    implicitHeight: available ? Math.min(246, Math.max(140, width * 0.23)) : 40
    activeFocusOnTab: true
    enabled: available
    Accessible.role: Accessible.Slider
    Accessible.name: Lithic.tr("Inspect recorded time")
    Accessible.description: Qt.formatDateTime(new Date(selected), "MMM d, hh:mm:ss")
    Accessible.onIncreaseAction: move(cursor + 1)
    Accessible.onDecreaseAction: move(cursor - 1)

    function nearest(t) {
        let best = 0
        for (let i = 1; i < points.length; ++i)
            if (Math.abs(points[i].time - t) < Math.abs(points[best].time - t)) best = i
        return best
    }
    function xFor(t) {
        return last > first ? Math.max(0, Math.min(1, (t - first) / (last - first))) * (width - 2) + 1 : width / 2
    }
    function move(i) {
        if (points.length > 0) seek(points[Math.max(0, Math.min(i, points.length - 1))].time)
    }
    Keys.onLeftPressed: move(cursor - 1)
    Keys.onDownPressed: move(cursor - 1)
    Keys.onRightPressed: move(cursor + 1)
    Keys.onUpPressed: move(cursor + 1)
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Home || event.key === Qt.Key_End) {
            move(event.key === Qt.Key_Home ? 0 : points.length - 1)
            event.accepted = true
        }
    }

    Label {
        visible: !plot.available
        anchors.centerIn: parent
        text: Lithic.tr("No readings for this metric in this period.")
        ink: Lithic.fg2
    }
    Canvas {
        id: trace
        visible: plot.available
        anchors.fill: parent
        readonly property color ink: Lithic.goldInk
        readonly property color grid: Lithic.vein
        onInkChanged: requestPaint()
        onGridChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            ctx.strokeStyle = grid
            ctx.lineWidth = 1
            ctx.beginPath()
            for (let i = 0; i <= 4; i++) {
                const y = Math.round((height - 1) * i / 4) + 0.5
                ctx.moveTo(0, y)
                ctx.lineTo(width, y)
            }
            ctx.stroke()
            ctx.strokeStyle = ink
            ctx.lineWidth = 2
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            ctx.beginPath()
            const cutoff = Math.max(40000, plot.duration / 500 * 2.5)
            let prev = 0
            for (const point of plot.points) {
                const value = point[plot.metric]
                if (value == null) {
                    prev = 0
                    continue
                }
                const x = plot.xFor(point.time)
                const y = 1 + (height - 2) * (1 - Math.max(0, Math.min(1, value / plot.ceiling)))
                if (!prev || point.time - prev > cutoff)
                    ctx.moveTo(x - 1, y)
                ctx.lineTo(x, y)
                prev = point.time
            }
            ctx.stroke()
        }
    }
    onPointsChanged: trace.requestPaint()
    onMetricChanged: trace.requestPaint()
    onDurationChanged: trace.requestPaint()
    Rectangle {
        visible: plot.available
        width: plot.activeFocus ? 3 : 1
        height: parent.height
        x: plot.xFor(plot.selected) - width / 2
        color: plot.activeFocus ? Lithic.focusColor : Lithic.fg2
        Rectangle {
            readonly property var point: plot.points[plot.cursor]
            readonly property real value: point ? point[plot.metric] ?? 0 : 0
            visible: !!point && point.time === plot.selected && point[plot.metric] != null
            anchors.horizontalCenter: parent.horizontalCenter
            y: 1 + (plot.height - 2) * (1 - Math.max(0, Math.min(1, value / plot.ceiling))) - height / 2
            width: LithicTokens.space.s2
            height: width
            color: Lithic.goldInk
            border.color: Lithic.ground
            border.width: Lithic.style.size.hairline
        }
    }
    MouseArea {
        anchors.fill: parent
        enabled: plot.available
        preventStealing: true
        cursorShape: Qt.CrossCursor
        function seekAt(x) {
            const t = plot.first + (plot.last - plot.first) * x / Math.max(1, width)
            plot.move(plot.nearest(t))
        }
        onPressed: mouse => { plot.forceActiveFocus(); seekAt(mouse.x) }
        onPositionChanged: mouse => { if (pressed) seekAt(mouse.x) }
    }
}
