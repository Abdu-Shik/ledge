import QtQuick
import qs.components
import qs.config
import qs.modules.settings

// Inline reply for a notification whose app supports it, shown while `open`. Enter or the send
// button sends, Esc closes. The window holding it must take the keyboard while `open` is true.
Item {
    id: root

    property var n
    property bool open: false
    signal closed()
    signal sent(string text)

    function send() { if (box.text.trim() !== "") root.sent(box.text.trim()) }

    visible: open
    implicitHeight: 30
    onOpenChanged: if (open) box.text = ""
    // Not in onOpenChanged: an item that is still hidden cannot take the focus.
    onVisibleChanged: if (visible) box.focusInput()

    TextBox {
        id: box
        anchors { left: parent.left; right: sendButton.left; rightMargin: 8 }
        height: parent.height
        placeholder: root.n?.inlineReplyPlaceholder || "Reply"
        onAccepted: root.send()
        onCancelled: root.closed()
    }
    Rectangle {
        id: sendButton
        anchors.right: parent.right
        width: parent.height
        height: parent.height
        radius: height / 2
        color: Theme.accent
        opacity: box.text.trim() !== "" ? 1 : 0.4
        Icon { anchors.centerIn: parent; name: "send"; color: Theme.accentInk; font.pixelSize: Theme.fsLead }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: root.send() }
    }
}
