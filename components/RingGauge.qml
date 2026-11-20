import QtQuick
import qs.config

// Circular fill gauge: a faint track plus a rounded arc from 12 o'clock, clockwise.
Canvas {
    id: root
    property real value: 0          // 0..1
    property color color: Theme.accent
    property color track: Theme.surface3
    property real lineWidth: 10

    property real shown: value
    Behavior on shown { NumberAnimation { duration: Theme.ms(350); easing.type: Easing.OutCubic } }

    onShownChanged: requestPaint()
    onColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        const r = (Math.min(width, height) - lineWidth) / 2
        const cx = width / 2, cy = height / 2
        const top = -Math.PI / 2
        ctx.lineWidth = lineWidth
        ctx.lineCap = "round"
        ctx.strokeStyle = track
        ctx.beginPath()
        ctx.arc(cx, cy, r, 0, Math.PI * 2)
        ctx.stroke()
        const f = Math.max(0, Math.min(1, shown))
        if (f > 0.004) {
            ctx.strokeStyle = color
            ctx.beginPath()
            ctx.arc(cx, cy, r, top, top + Math.PI * 2 * f)
            ctx.stroke()
        }
    }
}
