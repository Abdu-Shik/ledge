import QtQuick
import qs.components
import qs.config

// Value with − and + buttons for a SettingRow; the wheel steps too. The owner changes the value.
// Stepper { text: "20:00"; onStepped: d => … }   d = -1 or 1
Rectangle {
    id: root

    property string text
    signal stepped(int d)

    implicitWidth: 124
    implicitHeight: 32
    radius: 10
    color: Theme.surface2

    component Btn: Rectangle {
        id: btn
        property string icon
        property int d
        width: 28
        height: 28
        radius: 8
        anchors.verticalCenter: parent.verticalCenter
        color: btnHover.hovered ? Theme.track : "transparent"
        Icon { anchors.centerIn: parent; name: btn.icon; font.pixelSize: Theme.fsLead }
        HoverHandler { id: btnHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: root.stepped(btn.d) }
    }
    Btn { icon: "remove"; d: -1; anchors { left: parent.left; leftMargin: 2 } }
    Text {
        anchors.centerIn: parent
        text: root.text
        color: Theme.text
        font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.Medium }
    }
    Btn { icon: "add"; d: 1; anchors { right: parent.right; rightMargin: 2 } }
}
