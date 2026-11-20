import QtQuick
import qs.config

// One face of the closed centre notch; fades in while `active`.
Item {
    property bool active
    anchors.fill: parent
    opacity: active ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Theme.ms(140) } }
}
