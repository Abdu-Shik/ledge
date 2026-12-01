import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.services

// Window overview / switcher: a grid of live window previews on the focused monitor.
//   qs ipc call popups toggle overview     open or close
//   qs ipc call overview next | prev       open if needed, then move the selection (bind to Alt+Tab)
//   qs ipc call overview confirm           focus the selected window
// Inside: arrows / Tab move, Enter focuses, Esc closes, click a card to focus it.
PanelWindow {
    id: win

    readonly property bool shown: Popups.pinned === "overview"
    readonly property var windows: Hyprland.toplevels.values.filter(t => t.wayland !== null && t.title !== "")
    property int index: 0

    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: shown ? Qt.rgba(0, 0, 0, 0.6) : "transparent"
    visible: shown
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "ledge-overview"
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function move(step) {
        if (windows.length === 0) return
        index = (index + step + windows.length) % windows.length
    }
    function open(step) {
        if (!shown) {
            Popups.pinned = "overview"
            // Start on the window after the focused one, like Alt+Tab.
            const cur = windows.findIndex(t => t.activated)
            index = Math.max(0, cur)
        }
        move(step)
    }
    function focusWindow(t) {
        Popups.close()
        if (!t) return
        Quickshell.execDetached(["hyprctl", "eval",
            `hl.dispatch(hl.dsp.focus({ window = "address:0x${t.address.replace(/^0x/, "")}" }))`])
    }
    function confirm() { focusWindow(windows[index]) }

    // Plain toggle (popups toggle overview): start on the focused window.
    onShownChanged: if (shown && index >= windows.length) index = 0

    MouseArea { anchors.fill: parent; onClicked: Popups.close() }

    FocusScope {
        anchors.fill: parent
        focus: win.shown
        Keys.onEscapePressed: Popups.close()
        Keys.onReturnPressed: win.confirm()
        Keys.onEnterPressed: win.confirm()
        Keys.onTabPressed: win.move(1)
        Keys.onBacktabPressed: win.move(-1)
        Keys.onRightPressed: win.move(1)
        Keys.onLeftPressed: win.move(-1)

        Flow {
            id: grid
            anchors.centerIn: parent
            width: Math.min(parent.width - 160, 1500)
            spacing: 20

            readonly property real cardW: win.windows.length > 6 ? 300 : 360
            readonly property real cardH: cardW * 0.68
            // Center each row of cards.
            readonly property int perRow: Math.max(1, Math.floor((width + spacing) / (cardW + spacing)))
            leftPadding: Math.max(0, (width - Math.min(win.windows.length, perRow) * (cardW + spacing) + spacing) / 2)

            Repeater {
                // Only build cards (and their live ScreencopyViews) while open: hidden, they
                // would keep capturing every window in the background.
                model: win.shown ? win.windows : []

                Rectangle {
                    id: card
                    required property var modelData
                    required property int index
                    readonly property bool current: win.index === index
                    width: grid.cardW
                    height: grid.cardH + 44
                    radius: 18
                    color: current ? Theme.surface : Theme.bg
                    border { width: 2; color: current ? Theme.accent : "transparent" }

                    ColumnLayout {
                        anchors { fill: parent; margins: 10 }
                        spacing: 8
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 10
                            color: Theme.surface2
                            clip: true
                            ScreencopyView {
                                id: preview
                                anchors.fill: parent
                                captureSource: card.modelData.wayland
                                live: win.windows.length <= 8
                            }
                            // No preview (capture refused or not yet delivered): show the app class.
                            Text {
                                anchors.centerIn: parent
                                visible: !preview.hasContent
                                text: card.modelData.lastIpcObject?.class ?? ""
                                color: Theme.muted
                                font { family: Theme.fontMono; pixelSize: Theme.fsLead }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                Layout.fillWidth: true
                                text: card.modelData.title
                                elide: Text.ElideRight
                                color: Theme.text
                                font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.Medium }
                            }
                            Text {
                                text: card.modelData.workspace?.id ?? ""
                                color: Theme.muted
                                font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                            }
                        }
                    }

                    HoverHandler { cursorShape: Qt.PointingHandCursor; onHoveredChanged: if (hovered) win.index = card.index }
                    TapHandler { onTapped: win.focusWindow(card.modelData) }
                }
            }
        }

        Text {
            anchors.centerIn: parent
            visible: win.windows.length === 0
            text: "No windows"
            color: Theme.muted
            font { family: Theme.font; pixelSize: Theme.fsTitle }
        }
    }
}
