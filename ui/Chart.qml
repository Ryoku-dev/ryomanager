import QtQuick
import QtQuick.Layouts
import Lithic

Canvas {
    id: chart
    property var values: []
    property real ceiling: 0
    property color ink: Lithic.goldInk
    readonly property color grid: Lithic.alpha(Lithic.fg, Lithic.dark ? 0.13 : 0.16)
    Layout.fillWidth: true
    implicitHeight: 90
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onValuesChanged: requestPaint()
    onCeilingChanged: requestPaint()
    onInkChanged: requestPaint()
    onGridChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        if (width < 8 || height < 8) return
        ctx.fillStyle = grid
        const rows = height < 100 ? 2 : 4
        for (let i = 0; i <= rows; ++i)
            ctx.fillRect(0, Math.round((height - 1) * i / rows), width, 1)
        const cols = Math.max(4, Math.round(width / 72))
        for (let i = 1; i < cols; ++i)
            for (let j = 4; j < height; j += 6)
                ctx.fillRect(Math.round(width * i / cols), j, 1, 1)

        const top = ceiling || Math.max(1, ...values.filter(Number.isFinite)) * 1.05
        const fill = ctx.createLinearGradient(0, 0, 0, height)
        fill.addColorStop(0, Lithic.alpha(ink, 0.40))
        fill.addColorStop(1, Lithic.alpha(ink, 0.05))
        ctx.strokeStyle = ink
        ctx.lineWidth = 2
        ctx.lineJoin = "round"
        // Fill each continuous segment separately. A missing reading leaves a gap.
        for (let i = 0; i < values.length; ++i) {
            if (!Number.isFinite(values[i])) continue
            const start = i
            let x, y, left
            ctx.beginPath()
            while (i < values.length && Number.isFinite(values[i])) {
                x = values.length === 1 ? width - 3 : 3 + (width - 6) * i / (values.length - 1)
                y = height - 3 - (height - 6) * Math.min(1, Math.max(0, values[i] / top))
                if (i === start) { left = x; ctx.moveTo(x, y) }
                else ctx.lineTo(x, y)
                ++i
            }
            ctx.stroke()
            ctx.lineTo(x, height)
            ctx.lineTo(left, height)
            ctx.closePath()
            ctx.fillStyle = fill
            ctx.fill()
            if (i === values.length || i === start + 1) {
                ctx.beginPath()
                ctx.arc(x, y, 3, 0, Math.PI * 2)
                ctx.fillStyle = ink
                ctx.fill()
            }
        }
    }
}
