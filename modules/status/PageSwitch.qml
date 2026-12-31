import QtQuick
import qs.config

// On/off switch of the quick-settings rows and page headers.
Rectangle {
    id: sw
    property bool on: false
    signal toggled()

    implicitWidth: 46
    implicitHeight: 28
    radius: 14
    color: on ? Theme.accent : Theme.dim
    opacity: enabled ? 1 : 0.4
    Behavior on color { ColorAnimation { duration: Theme.ms(120) } }

    Rectangle {
        y: 4
        x: sw.on ? sw.width - width - 4 : 4
        width: 20
        height: 20
        radius: 10
        color: sw.on ? Theme.accentInk : Theme.text
        Behavior on x { NumberAnimation { duration: Theme.ms(120); easing.type: Easing.OutCubic } }
    }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: sw.toggled() }
}
