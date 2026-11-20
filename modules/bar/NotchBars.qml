import QtQuick
import qs.config
import qs.services

// Four spectrum bars for the notch; static when cava is not running.
Row {
    spacing: 2
    height: 12
    readonly property var v: Cava.playing ? Cava.grouped(4) : [0.5, 1, 0.2, 0.8]
    Repeater {
        model: 4
        Rectangle {
            required property int index
            anchors.bottom: parent.bottom
            width: 3
            height: 3 + (parent.v[index] ?? 0) * 9
            radius: 1
            color: Theme.accent
            Behavior on height { NumberAnimation { duration: Theme.ms(60) } }
        }
    }
}
