import QtQuick
import qs.config

// Red recording dot with a slow pulse (static under reduced motion is not detectable here, so
// the pulse is gentle: one halo every 1.6 s).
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
            running: parent.visible
            loops: Animation.Infinite
            ParallelAnimation {
                NumberAnimation { target: halo; property: "scale"; from: 1; to: 2.2; duration: 1300; easing.type: Easing.OutCubic }
                NumberAnimation { target: halo; property: "opacity"; from: 0.5; to: 0; duration: 1300 }
            }
            PauseAnimation { duration: 300 }
        }
    }
    Rectangle { anchors.fill: parent; radius: 5; color: Theme.rec }
}
