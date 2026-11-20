import QtQuick
import QtQuick.Layouts
import qs.config

// Folder path for a SettingRow: shown as a field with Change…; Change… makes it editable.
// Enter saves (`accepted(path)`), Esc or Cancel puts the old value back. No file dialog is needed.
RowLayout {
    id: root

    property string value
    signal accepted(string path)

    property bool editing: false
    spacing: 10

    function begin() {
        input.text = value
        editing = true
        input.forceActiveFocus()
        input.selectAll()
    }
    function commit() {
        const p = input.text.trim().replace(/\/+$/, "")
        if (p !== "" && (p.startsWith("/") || p.startsWith("~"))) root.accepted(p)
        editing = false
    }

    Rectangle {
        Layout.preferredWidth: root.editing ? 300 : Math.min(250, shown.implicitWidth + 24)
        implicitHeight: 30
        radius: 9
        color: Theme.surface2
        border.width: root.editing ? 1 : 0
        border.color: Theme.accent

        Text {
            id: shown
            visible: !root.editing
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideMiddle
            text: root.value
            color: Theme.textSoft
            font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.Medium }
        }
        TextInput {
            id: input
            visible: root.editing
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            color: Theme.text
            selectionColor: Theme.accent
            selectedTextColor: Theme.accentInk
            font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.Medium }
            // Keep Esc and the arrow keys from reaching the window (close / switch sections).
            Keys.onEscapePressed: e => { root.editing = false; e.accepted = true }
            Keys.onUpPressed: e => e.accepted = true
            Keys.onDownPressed: e => e.accepted = true
            onAccepted: root.commit()
            onActiveFocusChanged: if (!activeFocus && root.editing) root.editing = false
        }
    }

    PillButton {
        text: root.editing ? "Save" : "Change…"
        onActivated: root.editing ? root.commit() : root.begin()
    }
}
