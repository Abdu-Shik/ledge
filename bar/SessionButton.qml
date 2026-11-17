import QtQuick
import QtQuick.Layouts

// Round session-action button; `confirm` buttons need a second click within 3 s.
Rectangle {
    id: pb
    property string icon
    property string label
    property bool confirm: false
    property bool armed: false
    property int size: 36
    signal activated()

    Layout.preferredHeight: size
    implicitWidth: armed ? size + armedText.implicitWidth + 10 : size
    Layout.preferredWidth: implicitWidth
    radius: size / 2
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
