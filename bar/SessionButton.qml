import QtQuick
import QtQuick.Layouts

// Round session-action button; `confirm` buttons need a second click within 3 s.
Rectangle {
    id: pb
    property string icon
    property string label
    property bool confirm: false
    property bool armed: false
    signal activated()

    Layout.preferredHeight: 36
    implicitWidth: armed ? 36 + armedText.implicitWidth + 10 : 36
    Layout.preferredWidth: implicitWidth
    radius: 18
    color: armed ? Theme.attention : Theme.surface
    Behavior on implicitWidth { NumberAnimation { duration: 120 } }

    Row {
        anchors.centerIn: parent
        spacing: 6
        Icon { name: pb.icon; color: pb.armed ? "#2b1a08" : Theme.text; anchors.verticalCenter: parent.verticalCenter }
        Text {
            id: armedText
            visible: pb.armed
            text: "Confirm"
            color: "#2b1a08"
            anchors.verticalCenter: parent.verticalCenter
            font { family: Theme.font; pixelSize: 12; weight: Font.DemiBold }
        }
    }
    Timer { id: reset; interval: 3000; onTriggered: pb.armed = false }
    TapHandler {
        onTapped: {
            if (!pb.confirm || pb.armed) {
                pb.armed = false
                pb.activated()
            } else {
                pb.armed = true
                reset.restart()
            }
        }
    }
}
