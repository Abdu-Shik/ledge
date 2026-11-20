import QtQuick
import qs.config

// Filled area chart of `values` (oldest first), scaled to `maxValue` (0 = auto).
Canvas {
    id: root
    property var values: []
    property real maxValue: 1
    property color color: Theme.accent

    onValuesChanged: requestPaint()
    onColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        const v = values
        if (v.length < 2) return
        const top = maxValue > 0 ? maxValue : Math.max(1, ...v)
        const n = v.length - 1
        ctx.beginPath()
        ctx.moveTo(0, height)
        for (let i = 0; i <= n; i++)
            ctx.lineTo(i / n * width, height - Math.min(1, v[i] / top) * (height - 2) - 1)
        ctx.lineTo(width, height)
        ctx.closePath()
        ctx.fillStyle = Qt.rgba(color.r, color.g, color.b, 0.22)
        ctx.fill()
        ctx.beginPath()
        for (let i = 0; i <= n; i++) {
            const y = height - Math.min(1, v[i] / top) * (height - 2) - 1
            i === 0 ? ctx.moveTo(0, y) : ctx.lineTo(i / n * width, y)
        }
        ctx.strokeStyle = color
        ctx.lineWidth = 1.5
        ctx.stroke()
    }
}
