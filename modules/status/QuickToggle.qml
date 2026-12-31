import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config

// Quick toggle: icon button with its name below. On = soft accent tint; the solid accent stays
// for sliders and switches.
Item {
    id: t
    property string icon
    property string label
    property bool on: false
    signal toggled()

    Layout.fillWidth: true
    Layout.preferredWidth: 1
    implicitHeight: 52 + 8 + name.implicitHeight

    Rectangle {
        id: box
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width, 68)
        height: 52
        radius: 18
        color: t.on ? Qt.tint(Theme.surface, Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, hover.hovered ? 0.34 : 0.26))
            : hover.hovered ? Theme.surface3 : Theme.surface2
        Behavior on color { ColorAnimation { duration: Theme.ms(120) } }
        Icon { anchors.centerIn: parent; name: t.icon; color: t.on ? Theme.accent : Theme.text; font.pixelSize: 22 }
    }
    Text {
        id: name
        anchors { top: box.bottom; topMargin: 8; horizontalCenter: parent.horizontalCenter }
        width: Math.min(implicitWidth, t.width + 6)
        elide: Text.ElideRight
        text: t.label
        color: t.on ? Theme.text : Theme.textSoft
        font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium }
    }
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: t.toggled() }
}
