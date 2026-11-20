import Quickshell
import Quickshell.Wayland
import QtQuick
import qs.config
import qs.services

// Dashed outline around the region being recorded (one window per screen, click-through).
// Drawn just OUTSIDE the region so it never ends up in the video.
PanelWindow {
    id: win

    readonly property var r: Capture.recordRegion
    readonly property int gap: 2           // space between the region edge and the outline
    readonly property int line: 2

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {}
    visible: Capture.recording && r !== null
        && r.x < screen.x + screen.width && r.x + r.w > screen.x
        && r.y < screen.y + screen.height && r.y + r.h > screen.y
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "ledge-recording-outline"

    Canvas {
        id: canvas
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections { target: Capture; function onRecordRegionChanged() { canvas.requestPaint() } }

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const r = win.r
            if (!r) return
            // Centre of the stroke: `gap` + half a line outside the region.
            const o = win.gap + win.line / 2
            const x = r.x - win.screen.x - o, y = r.y - win.screen.y - o
            const w = r.w + 2 * o, h = r.h + 2 * o
            // Dark under-stroke keeps the dashes readable on light backgrounds.
            ctx.lineWidth = win.line + 2
            ctx.strokeStyle = "rgba(0, 0, 0, 0.45)"
            ctx.setLineDash([])
            ctx.strokeRect(x, y, w, h)
            ctx.lineWidth = win.line
            ctx.strokeStyle = Theme.rec
            ctx.setLineDash([9, 6])
            ctx.strokeRect(x, y, w, h)
        }
    }
}
