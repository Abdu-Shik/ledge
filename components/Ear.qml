import QtQuick
import QtQuick.Shapes
import qs.config

// Concave fillet that blends a notch into the screen edge.
// `corner` names the corner of this square that is filled black:
// "topLeft", "topRight", "bottomLeft", "bottomRight".
Shape {
    id: root
    property string corner: "topRight"
    property real size: Theme.ear

    width: size
    height: size
    preferredRendererType: Shape.CurveRenderer

    readonly property bool isRight: corner.endsWith("Right")
    readonly property bool isTop: corner.startsWith("top")

    ShapePath {
        fillColor: Theme.bg
        strokeWidth: -1

        // Start at the filled corner, run along the horizontal edge, return with an arc.
        startX: root.isRight ? root.size : 0
        startY: root.isTop ? 0 : root.size
        PathLine {
            x: root.isRight ? 0 : root.size
            y: root.isTop ? 0 : root.size
        }
        PathArc {
            x: root.isRight ? root.size : 0
            y: root.isTop ? root.size : 0
            radiusX: root.size
            radiusY: root.size
            direction: (root.isRight === root.isTop) ? PathArc.Clockwise : PathArc.Counterclockwise
        }
    }
}
