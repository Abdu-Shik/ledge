import QtQuick
import QtQuick.Shapes
import qs.config

// Stroke icon from SVG path data on a 24×24 grid (2 px stroke, round caps and joins), drawn at
// `size` px in `color`. Used where the design draws its own line icons instead of Material Symbols.
// Circles and rects must be given as path data too (one `d` string, subpaths joined).
Item {
    id: root

    property string path
    property color color: Theme.text
    property int size: 16

    implicitWidth: size
    implicitHeight: size

    Shape {
        width: 24
        height: 24
        scale: root.size / 24
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: root.color
            strokeWidth: 2
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.path }
        }
    }
}
