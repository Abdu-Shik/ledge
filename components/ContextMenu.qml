import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import qs.config

// Right-click menu shared by the shell. open(screen, x, y, items) shows it at (x, y) in that
// screen's coordinates, kept inside the screen. items is a list of
//   { text, icon (Material Symbols name, optional), action (function), danger, enabled }
// or { separator: true }. A pick, Esc or a click anywhere outside closes it; Up/Down/Enter work.
// It is a full-screen transparent overlay layer, so it holds the keyboard and sees every click
// outside the menu (a Hyprland focus grab on a popup never activated). Owners keep their surface
// open while `visible` is true; `dismissed` fires on close.
PanelWindow {
    id: root

    property var items: []
    property int current: -1
    // Open above the click instead of below it (the dock, at the bottom edge).
    property bool upward: false
    property real atX: 0
    property real atY: 0
    // False while fading out; the window hides once the fade ends.
    property bool live: false
    signal dismissed()

    function open(scr, x, y, list) {
        if (scr) screen = scr
        items = list
        current = -1
        atX = x
        atY = y
        hideTimer.stop()
        visible = true
        live = true
        keys.forceActiveFocus()
    }

    function close() {
        if (!visible || !live) return
        live = false
        hideTimer.restart()
    }

    Timer {
        id: hideTimer
        interval: Theme.ms(90)
        onTriggered: { root.visible = false; root.dismissed() }
    }

    function usable(i) {
        const it = items[i]
        return !!it && !it.separator && it.enabled !== false
    }

    function pick(i) {
        if (!usable(i)) return
        const action = items[i].action
        close()
        if (action) action()
    }

    // Move the keyboard selection, skipping separators and disabled items.
    function step(d) {
        const n = items.length
        let i = current
        for (let k = 0; k < n; k++) {
            i = i < 0 ? (d > 0 ? 0 : n - 1) : (i + d + n) % n
            if (usable(i)) { current = i; return }
        }
    }

    visible: false
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "ledge-menu"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Any click outside the menu closes it.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: root.close()
    }

    Item {
        id: keys
        focus: true
        Keys.onEscapePressed: root.close()
        Keys.onDownPressed: root.step(1)
        Keys.onUpPressed: root.step(-1)
        Keys.onReturnPressed: root.pick(root.current)
        Keys.onEnterPressed: root.pick(root.current)
    }

    Rectangle {
        id: box
        width: Math.max(180, Math.min(320, column.implicitWidth + 12))
        height: column.implicitHeight + 12
        // At the click, flipped to the other side when it would leave the screen, then clamped.
        x: Math.max(8, Math.min(root.atX + width > root.width - 8 ? root.atX - width : root.atX, root.width - width - 8))
        y: {
            const below = root.atY, above = root.atY - height
            const want = root.upward ? (above < 8 ? below : above) : (below + height > root.height - 8 ? above : below)
            return Math.max(8, Math.min(want, root.height - height - 8))
        }
        radius: 14
        // Slight fade and grow from the corner at the click; Hyprland's own layer animation is off
        // for this namespace (layer rule in dist/keybinds.lua).
        opacity: root.live ? 1 : 0
        scale: root.live ? 1 : 0.96
        transformOrigin: root.upward ? Item.BottomLeft : Item.TopLeft
        Behavior on opacity { NumberAnimation { duration: root.live ? Theme.ms(120) : Theme.ms(90); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: root.live ? Theme.ms(120) : Theme.ms(90); easing.type: Easing.OutCubic } }
        color: Theme.bg
        border.width: 1
        border.color: Theme.border

        // Clicks on the menu's padding and separators must not reach the outside catcher.
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

        ColumnLayout {
            id: column
            anchors { fill: parent; margins: 6 }
            spacing: 0

            Repeater {
                model: root.items

                Item {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property bool separator: modelData.separator === true
                    readonly property bool enabled_: modelData.enabled !== false
                    readonly property color ink: !enabled_ ? Theme.muted
                        : (modelData.danger ? Theme.error : Theme.text)

                    Layout.fillWidth: true
                    implicitWidth: separator ? 0 : row.implicitWidth + 20
                    implicitHeight: separator ? 9 : 34

                    Rectangle {
                        visible: entry.separator
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 8; rightMargin: 8 }
                        height: 1
                        color: Theme.border
                    }

                    Rectangle {
                        visible: !entry.separator
                        anchors.fill: parent
                        radius: 9
                        color: entry.enabled_ && (hover.hovered || root.current === entry.index)
                            ? (entry.modelData.danger ? Theme.recSurface : Theme.surface2) : "transparent"

                        RowLayout {
                            id: row
                            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                            spacing: 10
                            Icon {
                                visible: !!entry.modelData.icon
                                name: entry.modelData.icon ?? ""
                                color: entry.modelData.danger && entry.enabled_ ? Theme.error : Theme.muted
                                font.pixelSize: 17
                                Layout.preferredWidth: 18
                                horizontalAlignment: Text.AlignHCenter
                            }
                            Text {
                                Layout.fillWidth: true
                                text: entry.modelData.text ?? ""
                                color: entry.ink
                                elide: Text.ElideRight
                                font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.Medium }
                            }
                        }
                    }

                    HoverHandler {
                        id: hover
                        enabled: !entry.separator
                        cursorShape: entry.enabled_ ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onHoveredChanged: if (hovered && entry.enabled_) root.current = entry.index
                    }
                    TapHandler {
                        enabled: !entry.separator
                        onTapped: root.pick(entry.index)
                    }
                }
            }
        }
    }
}
