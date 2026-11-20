import QtQuick
import QtQuick.Layouts
import qs.config

// Small card: coloured dot + label, big value, one line of detail.
Tile {
    property color dot: Theme.accent
    property string label
    property string value
    property string sub

    implicitHeight: col.implicitHeight + 24

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
        spacing: 2
        RowLayout {
            spacing: 6
            Rectangle { Layout.preferredWidth: 8; Layout.preferredHeight: 8; radius: 4; color: dot }
            Text { text: label; color: Theme.muted; font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.DemiBold } }
        }
        Text { text: value; color: Theme.text; font { family: Theme.fontNum; pixelSize: 22; weight: Font.Medium } }
        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: sub
            color: Theme.muted
            font { family: Theme.font; pixelSize: Theme.fsCaption }
        }
    }
}
