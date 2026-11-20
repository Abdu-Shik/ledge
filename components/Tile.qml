import QtQuick
import qs.config

// Island tile: opaque, a faint top-to-bottom gradient and a 1 px highlight along the top edge
// for depth (no blur anywhere on the notch). Flat (Settings › Appearance) drops both.
Rectangle {
    id: root
    radius: 18
    gradient: Gradient {
        GradientStop { position: 0; color: Theme.raisedTiles ? Qt.lighter(Theme.surface, 1.12) : Theme.surface }
        GradientStop { position: 1; color: Theme.surface }
    }

    Rectangle {
        anchors { top: parent.top; left: parent.left; right: parent.right; leftMargin: root.radius; rightMargin: root.radius }
        height: 1
        visible: Theme.raisedTiles
        color: Qt.rgba(1, 1, 1, 0.05)
    }
}
