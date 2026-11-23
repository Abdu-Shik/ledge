import Quickshell
import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts
import qs.config

// Right-click menu shared by the shell. open(item, x, y, items) shows it at (x, y) in item's
// coordinates; it flips or slides to stay on screen. items is a list of
//   { text, icon (Material Symbols name, optional), action (function), danger, enabled }
// or { separator: true }. A pick, Esc or a click outside closes it; Up/Down/Enter work too.
// Owners keep their surface open while `visible` is true; `dismissed` fires on close (the pointer leaves it for the menu).
PopupWindow {
    id: root

    property var items: []
    property int current: -1
    // Open above the click instead of below it (the dock, at the bottom edge).
    property bool upward: false
    signal dismissed()

    function open(item, x, y, list) {
        if (visible) visible = false
        items = list
        current = -1
        anchor.item = item
        anchor.rect.x = x
        anchor.rect.y = y
        anchor.rect.width = 1
        anchor.rect.height = 1
        visible = true
        keys.forceActiveFocus()
    }

    function close() {
        if (!visible) return
        visible = false
        dismissed()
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
    anchor.edges: Edges.Top | Edges.Left
    anchor.gravity: (upward ? Edges.Top : Edges.Bottom) | Edges.Right
    anchor.adjustment: PopupAdjustment.All
    implicitWidth: Math.max(180, Math.min(320, column.implicitWidth + 12))
    implicitHeight: column.implicitHeight + 12

    HyprlandFocusGrab {
        windows: [root]
        active: root.visible
        onCleared: root.close()
    }

    Rectangle {
        anchors.fill: parent
        radius: 14
        color: Theme.bg
        border.width: 1
        border.color: Theme.border

        Item {
            id: keys
            focus: true
            Keys.onEscapePressed: root.close()
            Keys.onDownPressed: root.step(1)
            Keys.onUpPressed: root.step(-1)
            Keys.onReturnPressed: root.pick(root.current)
            Keys.onEnterPressed: root.pick(root.current)
        }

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
