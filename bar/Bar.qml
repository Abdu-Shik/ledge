import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Networking
import Quickshell.Bluetooth
import QtQuick
import QtQuick.Layouts

// Three separate layer surfaces so the space between notches stays click-through.
// Each surface is sized for its fully expanded popup and masked to the live notch.
Scope {
    id: root
    property var screen

    // Reserve the bar height once so tiled windows start below the notches.
    PanelWindow {
        screen: root.screen
        anchors { top: true; left: true; right: true }
        implicitHeight: 1
        exclusiveZone: Theme.barHeight
        color: "transparent"
        mask: Region {}
    }

    // Left edge drawer: app launcher
    Launcher { screen: root.screen }

    OsdWindow { screen: root.screen }

    // Settings window (Displays)
    Settings { screen: root.screen }

    // Bottom edge drawer: dock
    Dock { screen: root.screen }

    // Right edge drawer: notification center
    NotifCenter { screen: root.screen }

    // LEFT: workspaces
    PanelWindow {
        screen: root.screen
        anchors { top: true; left: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        implicitWidth: left.maxWidth
        // Fixed screen-tall surface: resizing a layer surface makes Hyprland animate it,
        // which looked like the popup dropping whenever its content grew.
        implicitHeight: Math.max(left.maxHeight, root.screen?.height ?? 1080)
        mask: Region { item: left }

        Notch {
            id: left
            side: "left"
            popupName: "workspaces"
            collapsedWidth: 168
            expandedWidth: 520

            header: RowLayout {
                anchors.fill: parent
                spacing: 8
                // Arch logo: opens the launcher drawer (same as tapping Super).
                Text {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.rightMargin: 4
                    text: "\uf303"
                    color: archHover.hovered || Popups.pinned === "launcher" ? Theme.accent : Theme.text
                    font { family: Theme.fontMono; pixelSize: 17 }
                    Behavior on color { ColorAnimation { duration: 120 } }
                    HoverHandler { id: archHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: Popups.toggle("launcher") }
                }
                Repeater {
                    model: 5
                    Rectangle {
                        required property int index
                        readonly property var ws: Hyprland.workspaces.values.find(w => w.id === index + 1)
                        readonly property bool active: Hyprland.focusedWorkspace?.id === index + 1
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: active ? 26 : 8
                        implicitHeight: 8
                        radius: 4
                        color: active ? Theme.accent : (ws ? Theme.textSoft : Theme.dim)
                        Behavior on implicitWidth { NumberAnimation { duration: 150 } }
                    }
                }
                Item { Layout.fillWidth: true }
                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: left.shown ? "Workspaces · " + (Hyprland.focusedMonitor?.name ?? "") : (Hyprland.focusedWorkspace?.id ?? "")
                    color: Theme.muted
                    font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                }
            }
            popup: WorkspacesPopup {}
        }
    }

    // CENTER: island
    PanelWindow {
        id: islandWindow
        screen: root.screen
        anchors { top: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        // Big enough for the widest/tallest tab; the mask keeps everything else click-through.
        implicitWidth: 780 + 2 * Theme.ear
        implicitHeight: Theme.barHeight + 470
        mask: Region { item: island }
        WlrLayershell.keyboardFocus: Popups.pinned === "island" && Popups.islandTab === "wallpapers" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        SystemClock { id: clock; precision: SystemClock.Minutes }

        // Pinned (Wallpapers tab): a click outside, or Esc, closes it.
        HyprlandFocusGrab {
            windows: [islandWindow]
            // One grab at a time: only the focused monitor's island holds it.
            active: Popups.pinned === "island" && Popups.islandTab === "wallpapers"
                && Hyprland.focusedMonitor?.name === root.screen?.name
            onCleared: Popups.close()
        }

        Notch {
            id: island
            anchors.horizontalCenter: parent.horizontalCenter
            side: "center"
            popupName: "island"
            // Wider while choosing an area or recording (the timer replaces the clock).
            collapsedWidth: Capture.selecting ? 290 : 240
            // Each tab sizes the island to its own content.
            expandedWidth: ({ overview: 560, performance: 680, wallpapers: 780 })[Popups.islandTab]

            header: Item {
                anchors.fill: parent
                // Left: orange dot while the screen is shared; red dot + timer while recording (open island).
                Row {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    spacing: 8
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8; height: 8; radius: 4
                        color: Share.active ? Theme.attention : "transparent"
                    }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        opacity: island.shown && Capture.recording ? 1 : 0
                        visible: opacity > 0.01
                        Behavior on opacity { NumberAnimation { duration: 140 } }
                        RecDot { anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            text: Capture.elapsedText
                            color: Theme.text
                            font { family: Theme.fontNum; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                        }
                    }
                    // Collapsed idle: short date to the left of the clock.
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: opacity > 0.01
                        opacity: !island.shown && !Capture.recording && !Capture.selecting ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        text: Qt.formatDateTime(clock.date, "ddd d")
                        color: Theme.muted
                        font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.Medium }
                    }
                }
                // Collapsed: the clock, or the recording timer, or the region prompt. Expanded: the tab switcher.
                Text {
                    anchors.centerIn: parent
                    visible: !Capture.recording && !Capture.selecting
                    text: Qt.formatDateTime(clock.date, "HH:mm")
                    opacity: island.shown ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    color: Theme.text
                    font { family: Theme.fontNum; pixelSize: Theme.fsLead; weight: Font.DemiBold; letterSpacing: 0.3 }
                }
                Row {
                    anchors.centerIn: parent
                    visible: Capture.recording
                    spacing: 10
                    opacity: island.shown ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    RecDot { anchors.verticalCenter: parent.verticalCenter }
                    Text {
                        text: Capture.elapsedText
                        color: Theme.text
                        font { family: Theme.fontNum; pixelSize: Theme.fsLead; weight: Font.DemiBold; letterSpacing: 0.3 }
                    }
                }
                Row {
                    anchors.centerIn: parent
                    visible: Capture.selecting
                    spacing: 8
                    opacity: island.shown ? 0 : 1
                    Icon { anchors.verticalCenter: parent.verticalCenter; name: "crop_free"; color: Theme.textSoft; font.pixelSize: Theme.fsLead }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Drag to choose an area"
                        color: Theme.textSoft
                        font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "· Esc"
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsBody }
                    }
                }
                IslandTabs {
                    anchors.centerIn: parent
                    opacity: island.shown ? 1 : 0
                    enabled: island.shown
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                }
                // Collapsed idle, nothing playing: notification count, else Do Not Disturb, else the
                // keyboard layout (only with more than one layout).
                Row {
                    id: idleRight
                    readonly property string mode: Cava.playing ? ""
                        : Notifs.count > 0 ? "notifs" : Notifs.quiet ? "dnd" : Keyboard.multi ? "layout" : ""
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: 3
                    opacity: !island.shown && !Capture.recording && !Capture.selecting && mode !== "" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: idleRight.mode !== "layout"
                        name: idleRight.mode === "dnd" || Notifs.quiet ? "notifications_off" : "notifications"
                        color: Theme.muted
                        font.pixelSize: Theme.fsLead
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: idleRight.mode === "notifs" || idleRight.mode === "layout"
                        text: idleRight.mode === "layout" ? Keyboard.code : Notifs.count
                        color: Theme.muted
                        font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.Medium }
                    }
                }
                // Live audio spectrum (cava). Fades away when nothing is playing.
                Row {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: 2
                    height: 14
                    opacity: Cava.playing ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 250 } }
                    Repeater {
                        model: Cava.bars
                        Rectangle {
                            required property int index
                            width: 3
                            height: 2 + (Cava.values[index] ?? 0) * 12
                            radius: 1
                            color: Theme.accent
                            anchors.bottom: parent.bottom
                            Behavior on height { NumberAnimation { duration: 60 } }
                        }
                    }
                }
            }
            popup: IslandPopup {}
        }
    }

    // RIGHT: status
    PanelWindow {
        id: statusWindow
        screen: root.screen
        anchors { top: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        implicitWidth: right.maxWidth
        // Fixed screen-tall surface: resizing a layer surface makes Hyprland animate it,
        // which looked like the popup dropping whenever its content grew.
        implicitHeight: Math.max(right.maxHeight, root.screen?.height ?? 1080)
        mask: Region { item: right }
        // Power page: arrow keys / Enter / Esc, and a click outside closes it.
        WlrLayershell.keyboardFocus: Popups.detail === "power" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        HyprlandFocusGrab {
            windows: [statusWindow]
            active: Popups.detail === "power" && Hyprland.focusedMonitor?.name === root.screen?.name
            onCleared: Popups.close()
        }

        PwObjectTracker { objects: [Pipewire.defaultAudioSink] }
        Binding { target: Popups; property: "rightExtent"; value: right.height }

        Notch {
            id: right
            anchors.right: parent.right
            side: "right"
            popupName: "status"
            collapsedWidth: 168
            expandedWidth: 380
            keepLaidOut: true

            header: RowLayout {
                anchors.fill: parent
                spacing: 12
                Item { Layout.fillWidth: true }
                Icon { visible: Keyboard.caps; name: "keyboard_capslock"; filled: true; color: Theme.accent }
                Text {
                    visible: Keyboard.multi
                    text: Keyboard.code
                    color: Theme.text
                    font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                }
                Icon { name: Networking.wifiEnabled ? "wifi" : "wifi_off" }
                Icon { name: Bluetooth.defaultAdapter?.enabled ? "bluetooth" : "bluetooth_disabled" }
                Icon {
                    name: (Pipewire.defaultAudioSink?.audio.muted ?? false) ? "volume_off" : "volume_up"
                }
                RowLayout {
                    id: battery
                    readonly property real p: UPower.displayDevice?.percentage ?? 0
                    readonly property real frac: p <= 1 ? p : p / 100
                    visible: UPower.displayDevice?.isPresent ?? false
                    spacing: 4
                    BatteryIcon { level: battery.frac; charging: !UPower.onBattery }
                    Text {
                        text: Math.round(battery.frac * 100)
                        color: Theme.text
                        font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                    }
                }
            }
            popup: StatusPopup { shown: right.shown }
        }
    }
}
