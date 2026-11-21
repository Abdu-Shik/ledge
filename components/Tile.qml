import QtQuick
import qs.config

// Island tile: opaque, a faint top-to-bottom gradient and a 1 px highlight along the top edge
// for depth (no blur anywhere on the notch). Flat (Settings › Appearance) drops both.
// `fill` replaces `color` (a gradient hides color); `raised: false` keeps one tile flat, e.g. a
// toggle while its accent fill shows that it is on.
Rectangle {
    id: root
    property color fill: Theme.surface
    property bool raised: Theme.raisedTiles

    radius: 18
    gradient: Gradient {
        GradientStop { position: 0; color: root.raised ? Qt.lighter(root.fill, 1.12) : root.fill }
        GradientStop { position: 1; color: root.fill }
    }

    Rectangle {
        anchors { top: parent.top; left: parent.left; right: parent.right; leftMargin: root.radius; rightMargin: root.radius }
        height: 1
        visible: root.raised
        color: Qt.rgba(1, 1, 1, 0.05)
    }
}
