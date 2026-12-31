import QtQuick
import QtQuick.Layouts
import qs.components

// Rounded card that stacks its children; `pad` is the space around them.
Tile {
    default property alias content: inner.data
    property real pad: 0
    property alias spacing: inner.spacing
    Layout.fillWidth: true
    implicitHeight: inner.implicitHeight + pad * 2
    radius: 20

    ColumnLayout {
        id: inner
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: parent.pad }
        spacing: 0
    }
}
