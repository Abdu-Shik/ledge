import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// Side slot of the closed centre notch (see NotchState): `kind` picks what it shows.
Item {
    id: slot
    property string kind
    property bool alignRight: false
    property date now
    Layout.fillWidth: true
    Layout.preferredWidth: 1
    Layout.fillHeight: true
    Row {
        anchors.verticalCenter: parent.verticalCenter
        x: slot.alignRight ? parent.width - width : 0
        width: Math.min(implicitWidth, slot.width)
        spacing: 6
        Text {
            visible: slot.kind === "date"
            anchors.verticalCenter: parent.verticalCenter
            text: Qt.formatDate(slot.now, "ddd d")
            color: Theme.muted
            font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.Medium }
        }
        Rectangle {
            visible: slot.kind === "share"
            anchors.verticalCenter: parent.verticalCenter
            width: 8; height: 8; radius: 4
            color: Theme.attention
        }
        Icon {
            visible: slot.kind === "track"
            anchors.verticalCenter: parent.verticalCenter
            name: "music_note"
            color: Theme.muted
            font.pixelSize: Theme.fsTitle
        }
        Text {
            visible: slot.kind === "track"
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, slot.width - 20)
            elide: Text.ElideRight
            text: NotchState.track
            textFormat: Text.PlainText
            color: Theme.textSoft
            font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.Medium }
        }
        NotchBars { visible: slot.kind === "bars"; anchors.verticalCenter: parent.verticalCenter }
        Icon {
            visible: slot.kind === "bolt"
            anchors.verticalCenter: parent.verticalCenter
            name: "bolt"
            filled: true
            color: Theme.accent
            font.pixelSize: Theme.fsTitle
        }
        Text {
            visible: slot.kind === "percent"
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(NotchState.battery * 100) + "%"
            color: Theme.text
            font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.DemiBold }
        }
    }
}
