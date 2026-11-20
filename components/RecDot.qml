import QtQuick
import qs.config

// Red recording dot with a slow pulse (one halo every 1.6 s); a plain dot under reduced motion.
Item {
    implicitWidth: 10
    implicitHeight: 10

    Rectangle {
        id: halo
        anchors.centerIn: parent
        width: 10; height: 10; radius: 5
        color: Theme.rec
        opacity: 0
        SequentialAnimation {
            running: parent.visible && !Theme.reduceMotion
            loops: Animation.Infinite
            ParallelAnimation {
                NumberAnimation { target: halo; property: "scale"; from: 1; to: 2.2; duration: Theme.ms(1300); easing.type: Easing.OutCubic }
                NumberAnimation { target: halo; property: "opacity"; from: 0.5; to: 0; duration: Theme.ms(1300) }
            }
            PauseAnimation { duration: Theme.ms(300) }
        }
    }
    Rectangle { anchors.fill: parent; radius: 5; color: Theme.rec }
}
