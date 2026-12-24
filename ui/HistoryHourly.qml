import QtQuick
import QtQuick.Layouts
import Lithic

Panel {
    id: map
    required property string metric
    required property string label
    required property var formatValue
    signal inspect(real time, real until)
    property var peaks: []
    property string errorMessage: ""
    property bool loading: true
    property int hovered: -1
    property int current: -1
    property int generation: 0
    readonly property int highlight: hovered >= 0 ? hovered : current
    readonly property real maximum: peaks.reduce((m, p) => Math.max(m, p.value), 0)
    readonly property var dates: {
        const d = new Date()
        if (!peaks.length) return []
        d.setHours(12, 0, 0, 0)
        const rows = []
        for (let i = 0; i <= 30; ++i) {
            rows.push(Qt.formatDateTime(d, "MMM d"))
            d.setDate(d.getDate() - 1)
        }
        return rows
    }
    readonly property var slotsByHour: {
        const slots = {}
        for (let i = 0; i < peaks.length; ++i) {
            const d = new Date(peaks[i].time)
            const day = dates.indexOf(Qt.formatDateTime(d, "MMM d"))
            const key = day * 24 + d.getHours()
            // Both copies of a repeated local hour stay selectable.
            if (!slots[key]) slots[key] = []
            slots[key].push(i)
        }
        return slots
    }

    function load() {
        refresh.stop()
        const ticket = ++generation
        manager.call("HourlyPeaks", [metric], result => {
            if (ticket !== generation) return
            errorMessage = ""
            const selected = peaks[current]?.time
            peaks = result || []
            current = peaks.findIndex(p => p.time === selected)
            if (current < 0) current = peaks.length - 1
            hovered = -1
            loading = false
            refresh.restart()
        }, message => {
            if (ticket !== generation) return
            loading = false
            errorMessage = message
            refresh.restart()
        })
    }
    function choose(index) {
        if (!peaks[index]) return
        const time = peaks[index].time
        const t = new Date(time)
        const start = time - t.getMinutes() * 60000 - t.getSeconds() * 1000 - t.getMilliseconds()
        inspect(time, start + 3600000 - 1)
    }
    function description() {
        const point = peaks[highlight]
        return point ? Qt.formatDateTime(new Date(point.time), "MMM d, hh:mm:ss t") + " · " + formatValue(metric, point.value)
                     : Lithic.tr("Choose an hour to inspect its peak.")
    }

    onMetricChanged: if (generation) { loading = true; peaks = []; load() }
    Component.onCompleted: load()
    Timer { id: refresh; interval: 60000; onTriggered: map.load() }
    BodyText {
        muted: true
        text: map.loading ? Lithic.tr("Reading history…") : map.errorMessage || (!map.peaks.length
            ? Lithic.tr("No saved readings for %1.").arg(map.label.toLowerCase())
            : Lithic.tr("Last 30 days · Peak %1 · Select a block to inspect its hour.").arg(map.formatValue(map.metric, map.maximum)))
    }
    RowLayout {
        visible: !!map.peaks.length
        Layout.fillWidth: true
        BodyText { text: map.description() }
        Action { text: Lithic.tr("Inspect hour"); onClicked: map.choose(map.highlight) }
    }
    // Draw the 744 time slots in one surface. No per-cell controls or animations
    // are needed, and keyboard movement skips all the empty hours.
    Canvas {
        id: grid
        visible: !!map.peaks.length
        Layout.fillWidth: true
        readonly property var fontToken: Lithic.typeStyle("monoSm", Lithic.style)
        readonly property int rowHeight: Math.max(17, fontToken.lineHeight)
        readonly property real gutter: 65
        readonly property real cellWidth: (width - gutter) / 24
        readonly property color ink: Lithic.goldInk
        readonly property color textInk: Lithic.fg2
        readonly property color empty: Lithic.vein
        readonly property color cursor: Lithic.focusColor
        implicitHeight: rowHeight * (map.dates.length + 1)
        activeFocusOnTab: true
        Accessible.role: Accessible.Slider
        Accessible.name: Lithic.tr("Hourly peaks for %1").arg(map.label)
        Accessible.description: map.description()
        Accessible.onIncreaseAction: select(map.current + 1)
        Accessible.onDecreaseAction: select(map.current - 1)
        Accessible.onPressAction: map.choose(map.current)
        function select(index) {
            map.hovered = -1
            map.current = Math.max(0, Math.min(index, map.peaks.length - 1))
        }
        Keys.onLeftPressed: select(map.current - 1)
        Keys.onRightPressed: select(map.current + 1)
        Keys.onReturnPressed: map.choose(map.current)
        Keys.onSpacePressed: map.choose(map.current)
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onInkChanged: requestPaint()
        onTextInkChanged: requestPaint()
        onEmptyChanged: requestPaint()
        onCursorChanged: requestPaint()
        onActiveFocusChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            ctx.font = fontToken.pixelSize + "px sans-serif"
            ctx.textBaseline = "middle"
            ctx.fillStyle = textInk
            for (let i = 0; i < 24; i += cellWidth < 20 ? 2 : 1)
                ctx.fillText(String(i).padStart(2, "0"), gutter + cellWidth * i, rowHeight / 2)
            for (let row = 0; row < map.dates.length; ++row) {
                const y = (row + 1) * rowHeight
                ctx.fillStyle = textInk
                ctx.fillText(map.dates[row], 0, y + rowHeight / 2)
                for (let col = 0; col < 24; ++col) {
                    const x = gutter + col * cellWidth
                    const ids = map.slotsByHour[row * 24 + col] || []
                    ctx.fillStyle = empty
                    ctx.fillRect(x, y, cellWidth - 2, rowHeight - 2)
                    for (let k = 0; k < ids.length; ++k) {
                        const w = (cellWidth - 2) / ids.length
                        const idx = ids[k]
                        ctx.fillStyle = Lithic.alpha(ink, 0.18 + 0.82 * map.peaks[idx].value / Math.max(0.001, map.maximum))
                        ctx.fillRect(x + k * w, y, w, rowHeight - 2)
                        if (idx === map.highlight) {
                            ctx.strokeStyle = grid.activeFocus ? cursor : textInk
                            ctx.lineWidth = 2
                            ctx.strokeRect(x + k * w, y, w, rowHeight - 2)
                        }
                    }
                }
            }
        }
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: map.hovered >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
            function lookup(x, y) {
                const col = (x - grid.gutter) / grid.cellWidth
                if (col < 0 || col >= 24) return -1
                const key = (Math.floor(y / grid.rowHeight) - 1) * 24 + Math.floor(col)
                const ids = map.slotsByHour[key]
                return ids ? ids[Math.floor((col % 1) * ids.length)] : -1
            }
            onPositionChanged: mouse => map.hovered = lookup(mouse.x, mouse.y)
            onExited: map.hovered = -1
            onClicked: mouse => map.choose(lookup(mouse.x, mouse.y))
        }
    }
    onHighlightChanged: grid.requestPaint()
    onSlotsByHourChanged: grid.requestPaint()
}
