import QtQuick
import qs.config

// One-line text field for a SettingRow (network name, Wi-Fi password). Enter emits `accepted`,
// Esc emits `cancelled`; neither key reaches the Settings window (close / switch sections).
Rectangle {
    id: box

    property alias text: input.text
    property string placeholder
    property bool password: false
    signal accepted()
    signal cancelled()

    function focusInput() { input.forceActiveFocus() }

    implicitWidth: 200
    implicitHeight: 30
    radius: 9
    color: Theme.surface2
    border.width: 1
    border.color: input.activeFocus ? Theme.accent : Theme.border

    TextInput {
        id: input
        anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        echoMode: box.password ? TextInput.Password : TextInput.Normal
        color: Theme.text
        selectionColor: Theme.accent
        selectedTextColor: Theme.accentInk
        font { family: Theme.font; pixelSize: Theme.fsBody }
        Keys.onEscapePressed: e => { box.cancelled(); e.accepted = true }
        Keys.onUpPressed: e => e.accepted = true
        Keys.onDownPressed: e => e.accepted = true
        onAccepted: box.accepted()

        Text {
            visible: input.text === ""
            anchors.verticalCenter: parent.verticalCenter
            text: box.placeholder
            color: Theme.muted
            font: input.font
        }
    }
    HoverHandler { cursorShape: Qt.IBeamCursor }
}
