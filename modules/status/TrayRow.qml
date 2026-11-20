import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import qs.config

// Status-notifier (tray) icons. Left click activates the app (or opens its menu for menu-only
// items), right click opens its menu, middle click is the secondary action, wheel scrolls.
Flow {
    id: root

    readonly property var items: SystemTray.items.values.filter(i => i.status !== Status.Passive)
    // Menu handler needs a window to anchor to.
    property var host: QsWindow.window

    visible: items.length > 0
    spacing: 6

    Repeater {
        model: root.items

        Rectangle {
            id: cell
            required property var modelData
            width: 36
            height: 36
            radius: 10
            color: hover.hovered ? Theme.surface2 : Theme.surface

            IconImage {
                anchors.centerIn: parent
                implicitSize: 20
                source: cell.modelData.icon
            }
            // Attention indicator
            Rectangle {
                visible: cell.modelData.status === Status.NeedsAttention
                width: 8; height: 8; radius: 4
                color: Theme.attention
                anchors { top: parent.top; right: parent.right; margins: 5 }
            }

            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                acceptedButtons: Qt.LeftButton
                onTapped: {
                    if (cell.modelData.onlyMenu && cell.modelData.hasMenu) cell.menu()
                    else cell.modelData.activate()
                }
            }
            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: if (cell.modelData.hasMenu) cell.menu()
            }
            TapHandler {
                acceptedButtons: Qt.MiddleButton
                onTapped: cell.modelData.secondaryActivate()
            }
            WheelHandler { onWheel: e => cell.modelData.scroll(e.angleDelta.y, false) }

            function menu() {
                const p = cell.mapToItem(null, 0, cell.height)
                cell.modelData.display(root.host, p.x, p.y)
            }
        }
    }
}
