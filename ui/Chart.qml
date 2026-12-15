import QtQuick
import QtQuick.Layouts
import Lithic

Canvas {
    id: chart
    property var values: []
    property real ceiling: 0
    property color ink: Lithic.goldInk
    readonly property color grid: Lithic.vein
    Layout.fillWidth: true
    implicitHeight: 90
    onValuesChanged: requestPaint()
    onCeilingChanged: requestPaint()
    onInkChanged: requestPaint()
    onGridChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        ctx.strokeStyle = grid
        ctx.lineWidth = 1
        ctx.beginPath()
        for (let i = 0; i <= 4; ++i) {
            const y = Math.round((height - 1) * i / 4) + 0.5
            ctx.moveTo(0, y)
            ctx.lineTo(width, y)
        }
        ctx.stroke()
        const top = ceiling || Math.max(1, ...values.filter(Number.isFinite))
        ctx.strokeStyle = ink
        ctx.lineWidth = 2
        ctx.lineJoin = "round"
        ctx.beginPath()
        let connected = false
        for (let i = 0; i < values.length; ++i) {
            const v = values[i]
            if (!Number.isFinite(v)) { connected = false; continue }
            const x = width * i / Math.max(1, values.length - 1)
            const y = height - 2 - (height - 4) * Math.min(1, Math.max(0, v / top))
            if (connected) ctx.lineTo(x, y)
            else ctx.moveTo(x, y)
            connected = true
        }
        ctx.stroke()
    }
}
