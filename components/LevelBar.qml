import QtQuick
import QtQuick.Layouts
import qs.config

// Thin slider: click or drag to set, wheel to nudge.
Rectangle {
    id: sl
    property real value: 0
    signal moved(real v)
    signal scrolled(real direction)

    Layout.preferredHeight: 8
    radius: 4
    color: Theme.track

    Rectangle {
        width: parent.width * Math.max(0, Math.min(1, sl.value))
        height: parent.height
        radius: 4
        color: Theme.accent
    }
    // Generous hit area around the thin track.
    MouseArea {
        anchors { fill: parent; topMargin: -10; bottomMargin: -10 }
        cursorShape: Qt.PointingHandCursor
        function setFromX(x) { sl.moved(Math.max(0, Math.min(1, x / width))) }
        onPressed: mouse => setFromX(mouse.x)
        onPositionChanged: mouse => { if (pressed) setFromX(mouse.x) }
        onWheel: wheel => sl.scrolled(wheel.angleDelta.y > 0 ? 1 : -1)
    }
}
