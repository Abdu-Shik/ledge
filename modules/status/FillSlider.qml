import QtQuick
import qs.components
import qs.config

// Thick slider for quick settings: the whole bar is the grab area. Drag or click to set, wheel to
// nudge, click the icon for `iconTapped` (mute). The fill never gets shorter than the icon, so the
// icon always sits on it.
Rectangle {
    id: sl
    property real value: 0                  // 0..1
    property string icon: ""
    property string text: Math.round(value * 100) + "%"
    property color fill: Theme.accent
    property color ink: Theme.accentInk
    property bool off: false                // muted: grey fill
    property bool small: false              // app volumes
    signal moved(real v)
    signal scrolled(real direction)
    signal iconTapped()

    implicitHeight: small ? 40 : 52
    radius: small ? 14 : 18
    color: Theme.surface2

    readonly property real level: Math.max(0, Math.min(1, value))
    readonly property color inkNow: off ? Theme.text : ink

    // Value on the empty part; the copy inside the fill covers it where the fill reaches.
    component Value: Text {
        text: sl.text
        height: sl.height
        verticalAlignment: Text.AlignVCenter
        font { family: Theme.fontNum; pixelSize: Theme.fsLead; weight: Font.Medium }
    }
    Value { id: valueText; x: sl.width - width - 18; color: Theme.text }

    Rectangle {
        width: sl.height + (sl.width - sl.height) * sl.level
        height: parent.height
        radius: sl.radius
        color: sl.off ? Theme.dim : sl.fill
        clip: true
        Behavior on color { ColorAnimation { duration: Theme.ms(120) } }
        Value { x: valueText.x; color: sl.inkNow }
        Icon {
            x: (sl.height - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            name: sl.icon
            color: sl.inkNow
            font.pixelSize: sl.small ? 18 : 22
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        preventStealing: true               // the list pages scroll
        property bool dragging: false
        property real startX: 0
        function put(x) { sl.moved(Math.max(0, Math.min(1, (x - sl.height / 2) / (width - sl.height)))) }
        onPressed: mouse => {
            startX = mouse.x
            // On the icon: wait to see whether it is a click or a drag.
            dragging = mouse.x > sl.height
            if (dragging) put(mouse.x)
        }
        onPositionChanged: mouse => {
            if (!pressed) return
            if (Math.abs(mouse.x - startX) > 6) dragging = true
            if (dragging) put(mouse.x)
        }
        onReleased: { if (!dragging) sl.iconTapped(); dragging = false }
        onCanceled: dragging = false
        onWheel: wheel => { if (wheel.angleDelta.y) sl.scrolled(wheel.angleDelta.y > 0 ? 1 : -1) }
    }
}
