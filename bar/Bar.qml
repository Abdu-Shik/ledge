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
            // Closed width follows what the notch shows (see NotchState); only the width changes.
            collapsedWidth: islandHeader.want
            // Each tab sizes the island to its own content.
            expandedWidth: ({ overview: 720, performance: 680, wallpapers: 780 })[Popups.islandTab]

            header: Item {
                id: islandHeader
                anchors.fill: parent

                // Which face the closed notch shows: the area prompt, a transient, or the
                // clock with its two side slots.
                readonly property string face: Capture.selecting ? "select"
                    : NotchState.flash !== "" ? NotchState.flash : "normal"
                readonly property bool solo: NotchState.items.length === 1
                readonly property real want: face === "select" ? 290
                    : face === "osd" ? (Osd.kind === "caps" ? 260 : 300)
                    : face === "device" ? Math.max(320, deviceLabel.implicitWidth + 2 * 56 + 32)
                    : (solo && NotchState.left === "audio") ? 300 : 240

                // Side slot contents for the normal face.
                readonly property string leftKind: NotchState.items.length === 0 ? "date"
                    : NotchState.left === "audio" ? (solo ? "track" : "bars")
                    : NotchState.left === "charging" ? "bolt" : "share"
                readonly property string rightKind: NotchState.items.length === 0 ? ""
                    : solo ? (NotchState.left === "audio" ? "bars" : NotchState.left === "charging" ? "percent" : "")
                    : NotchState.right === "audio" ? "bars"
                    : NotchState.right === "charging" ? "bolt" : "share"

                component Face: Item {
                    property bool active
                    anchors.fill: parent
                    opacity: active ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }
                }

                // Four spectrum bars; static when cava is not running.
                component Bars: Row {
                    spacing: 2
                    height: 12
                    readonly property var v: Cava.playing ? Cava.grouped(4) : [0.5, 1, 0.2, 0.8]
                    Repeater {
                        model: 4
                        Rectangle {
                            required property int index
                            anchors.bottom: parent.bottom
                            width: 3
                            height: 3 + (parent.v[index] ?? 0) * 9
                            radius: 1
                            color: Theme.accent
                            Behavior on height { NumberAnimation { duration: 60 } }
                        }
                    }
                }

                component Slot: Item {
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
                            font.pixelSize: Theme.fsLead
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
                        Bars { visible: slot.kind === "bars"; anchors.verticalCenter: parent.verticalCenter }
                        Icon {
                            visible: slot.kind === "bolt"
                            anchors.verticalCenter: parent.verticalCenter
                            name: "bolt"
                            filled: true
                            color: Theme.accent
                            font.pixelSize: Theme.fsLead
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

                // Normal: side slots around the clock, or the recording timer in its place.
                Face {
                    active: !island.shown && islandHeader.face === "normal"
                    RowLayout {
                        anchors.fill: parent
                        spacing: 8
                        Slot { kind: islandHeader.leftKind; now: clock.date }
                        Text {
                            visible: !Capture.recording
                            Layout.alignment: Qt.AlignVCenter
                            text: Qt.formatDateTime(clock.date, "HH:mm")
                            color: Theme.text
                            font { family: Theme.fontNum; pixelSize: Theme.fsLead; weight: Font.DemiBold; letterSpacing: 0.3 }
                        }
                        Row {
                            visible: Capture.recording
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 10
                            RecDot { anchors.verticalCenter: parent.verticalCenter }
                            Text {
                                text: Capture.elapsedText
                                color: Theme.text
                                font { family: Theme.fontNum; pixelSize: Theme.fsLead; weight: Font.DemiBold; letterSpacing: 0.3 }
                            }
                        }
                        Slot { kind: islandHeader.rightKind; alignRight: true }
                    }
                }

                // Volume / brightness: level bar in the centre. Caps lock: a label.
                Face {
                    active: !island.shown && islandHeader.face === "osd"
                    RowLayout {
                        anchors.fill: parent
                        spacing: 8
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: Osd.icon
                                filled: Osd.kind === "caps" && Osd.capsOn
                                color: Osd.kind === "caps" && Osd.capsOn ? Theme.accent : Theme.text
                                font.pixelSize: Theme.fsLead
                            }
                        }
                        Text {
                            visible: Osd.kind === "caps"
                            Layout.alignment: Qt.AlignVCenter
                            text: Osd.capsOn ? "Caps Lock on" : "Caps Lock off"
                            color: Theme.text
                            font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                        }
                        Rectangle {
                            visible: Osd.kind !== "caps"
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredWidth: 130
                            Layout.preferredHeight: 6
                            radius: 3
                            color: Theme.track
                            Rectangle {
                                width: parent.width * (Osd.muted ? 0 : Math.min(1, Osd.level))
                                height: parent.height
                                radius: 3
                                color: Theme.accent
                                Behavior on width { NumberAnimation { duration: 80 } }
                            }
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            Text {
                                visible: Osd.kind !== "caps"
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                text: Osd.muted ? "mute" : Math.round(Osd.level * 100)
                                color: Osd.muted ? Theme.attention : Theme.text
                                font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                            }
                        }
                    }
                }

                // Bluetooth device connected: replaces the time for a few seconds.
                Face {
                    active: !island.shown && islandHeader.face === "device"
                    RowLayout {
                        anchors.fill: parent
                        spacing: 8
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: NotchState.deviceIcon
                                color: Theme.accent
                                font.pixelSize: Theme.fsLead
                            }
                        }
                        Text {
                            id: deviceLabel
                            Layout.alignment: Qt.AlignVCenter
                            text: NotchState.deviceName + " connected"
                            textFormat: Text.PlainText
                            color: Theme.text
                            font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                        }
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            Text {
                                visible: NotchState.deviceBattery >= 0
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                text: NotchState.deviceBattery + "%"
                                color: Theme.text
                                font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.DemiBold }
                            }
                        }
                    }
                }

                // Picking an area for a screenshot or recording.
                Face {
                    active: !island.shown && islandHeader.face === "select"
                    Row {
                        anchors.centerIn: parent
                        spacing: 8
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
                }

                // Open: share dot (and the recording timer) left, tab switcher centre, spectrum right.
                Item {
                    anchors.fill: parent
                    opacity: island.shown ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                    Row {
                        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                        spacing: 8
                        Rectangle {
                            visible: Share.active
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8; height: 8; radius: 4
                            color: Theme.attention
                        }
                        RecDot { visible: Capture.recording; anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            visible: Capture.recording
                            text: Capture.elapsedText
                            color: Theme.text
                            font { family: Theme.fontNum; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                        }
                    }
                    IslandTabs {
                        anchors.centerIn: parent
                        enabled: island.shown
                    }
                    Bars {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        opacity: Cava.playing ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 250 } }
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
            popup: StatusPopup { shown: right.shown; screenName: root.screen?.name ?? "" }
        }
    }
}
