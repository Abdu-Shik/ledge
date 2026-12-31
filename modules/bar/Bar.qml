import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Networking
import Quickshell.Bluetooth
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.modules.dock
import qs.modules.island
import qs.modules.launcher
import qs.modules.notifications
import qs.modules.osd
import qs.modules.settings
import qs.modules.status
import qs.modules.workspaces
import qs.services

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
        mask: Region { item: left.hitItem }

        Notch {
            id: left
            side: "left"
            popupName: "workspaces"
            screenName: root.screen?.name ?? ""
            // A special workspace is open on this screen (Super+S, 3-finger swipe).
            readonly property bool special: Hypr.specialOn(screenName)
            hoverOpens: Prefs.bar.workspacePreview
            // Closed: as wide as its content (logo, workspaces, badge), no fixed minimum.
            collapsedWidth: 0
            expandedWidth: 520

            header: RowLayout {
                id: wsRow
                // Inside the Repeater below, `left` resolves to something other than the notch,
                // so the dots read the flag from here.
                readonly property bool special: left.special
                anchors.fill: parent
                spacing: 8
                // Arch logo: opens the launcher drawer (same as tapping Super).
                Text {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.rightMargin: 4
                    text: "\uf303"
                    color: archHover.hovered || (Popups.pinned === "launcher" && Popups.pinnedScreen === root.screen?.name) ? Theme.accent : Theme.text
                    font { family: Theme.fontMono; pixelSize: 17 }
                    Behavior on color { ColorAnimation { duration: Theme.ms(120) } }
                    HoverHandler { id: archHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: Popups.toggle("launcher") }
                }
                // Settings › Bar › Left pill: dots (active one stretched) or numbers.
                Repeater {
                    model: Prefs.bar.workspaces ? Prefs.bar.workspaceCount : 0
                    Item {
                        id: wsItem
                        required property int index
                        readonly property var ws: Hyprland.workspaces.values.find(w => w.id === index + 1)
                        readonly property bool active: Hyprland.focusedWorkspace?.id === index + 1
                        // While special is open here, the workspace under it keeps its wide dot but greys out.
                        readonly property color tint: active ? (wsRow.special ? Qt.tint(Theme.dim, Qt.rgba(Theme.muted.r, Theme.muted.g, Theme.muted.b, 0.5)) : Theme.accent) : (ws ? Theme.textSoft : Theme.dim)
                        readonly property bool numbers: Prefs.bar.workspaceStyle === "numbers"
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: numbers ? Math.max(10, num.implicitWidth) : (active ? 26 : 8)
                        implicitHeight: numbers ? num.implicitHeight : 8
                        Behavior on implicitWidth { NumberAnimation { duration: Theme.ms(150) } }

                        Rectangle {
                            visible: !wsItem.numbers
                            anchors.fill: parent
                            radius: 4
                            color: wsItem.tint
                            Behavior on color { ColorAnimation { duration: Theme.ms(150) } }
                        }
                        Text {
                            id: num
                            visible: wsItem.numbers
                            anchors.centerIn: parent
                            text: wsItem.index + 1
                            color: wsItem.tint
                            Behavior on color { ColorAnimation { duration: Theme.ms(150) } }
                            font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: wsItem.active ? Font.Bold : Font.DemiBold }
                        }
                    }
                }
                Item { Layout.fillWidth: true; visible: wsBadge.visible }
                // Special workspace open on this screen: its icon crossfades with the number.
                Item {
                    id: wsBadge
                    // Out of the layout when it would show nothing, so it leaves no gap.
                    visible: !repeats || icon
                    readonly property bool icon: left.special && !left.shown
                    // Numbers style already shows the active workspace in the row; the number on the
                    // right only repeats it. Kept when the active workspace is past the row's count.
                    readonly property bool repeats: !left.shown && Prefs.bar.workspaces
                        && Prefs.bar.workspaceStyle === "numbers"
                        && (Hyprland.focusedWorkspace?.id ?? 0) >= 1
                        && (Hyprland.focusedWorkspace?.id ?? 0) <= Prefs.bar.workspaceCount
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: icon ? specialPill.implicitWidth : wsLabel.implicitWidth
                    implicitHeight: Math.max(specialPill.implicitHeight, wsLabel.implicitHeight)

                    Rectangle {
                        id: specialPill
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        implicitWidth: 22
                        implicitHeight: 18
                        radius: 9
                        color: Theme.accent
                        opacity: wsBadge.icon ? 1 : 0
                        scale: wsBadge.icon ? 1 : 0.6
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: Theme.ms(180); easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: Theme.ms(180); easing.type: Easing.OutCubic } }
                        Icon {
                            anchors.centerIn: parent
                            name: "layers"
                            filled: true
                            color: Theme.accentInk
                            font.pixelSize: 13
                        }
                    }
                    Text {
                        id: wsLabel
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        opacity: wsBadge.icon || wsBadge.repeats ? 0 : 1
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: Theme.ms(180); easing.type: Easing.OutCubic } }
                        text: left.shown ? "Workspaces · " + (Hyprland.focusedMonitor?.name ?? "") : (Hyprland.focusedWorkspace?.id ?? "")
                        color: Theme.muted
                        font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                    }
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
        mask: Region { item: island.hitItem }
        WlrLayershell.keyboardFocus: island.pinnedHere && Popups.islandTab === "wallpapers" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        SystemClock { id: clock; precision: SystemClock.Minutes }
        // Its tick timer is monotonic and stalls across suspend: re-read the time on wake.
        Connections { target: Idle; function onResumed() { clock.enabled = false; clock.enabled = true } }

        // Pinned (Wallpapers tab): a click outside, or Esc, closes it.
        HyprlandFocusGrab {
            windows: [islandWindow]
            // One grab at a time: only the focused monitor's island holds it.
            active: island.pinnedHere && Popups.islandTab === "wallpapers"
            onCleared: Popups.close()
        }

        Notch {
            id: island
            anchors.horizontalCenter: parent.horizontalCenter
            side: "center"
            popupName: "island"
            screenName: root.screen?.name ?? ""
            // Settings › Island › Opening
            hoverOpens: Prefs.island.openOnHover
            openDelay: Prefs.island.openDelay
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
                readonly property string leftKind: NotchState.items.length === 0 ? (Prefs.island.date ? "date" : "")
                    : NotchState.left === "audio" ? (solo ? "track" : "bars")
                    : NotchState.left === "charging" ? "bolt" : "share"
                readonly property string rightKind: NotchState.items.length === 0 ? ""
                    : solo ? (NotchState.left === "audio" ? "bars" : NotchState.left === "charging" ? "percent" : "")
                    : NotchState.right === "audio" ? "bars"
                    : NotchState.right === "charging" ? "bolt" : "share"

                // Normal: side slots around the clock, or the recording timer in its place.
                NotchFace {
                    active: !island.shown && islandHeader.face === "normal"
                    RowLayout {
                        anchors.fill: parent
                        spacing: 8
                        NotchSlot { kind: islandHeader.leftKind; now: clock.date }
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
                        NotchSlot { kind: islandHeader.rightKind; alignRight: true }
                    }
                }

                // Volume / brightness: level bar in the centre. Caps lock: a label.
                NotchFace {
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
                                font.pixelSize: Theme.fsTitle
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
                                Behavior on width { NumberAnimation { duration: Theme.ms(80) } }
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
                NotchFace {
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
                                font.pixelSize: Theme.fsTitle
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
                NotchFace {
                    active: !island.shown && islandHeader.face === "select"
                    Row {
                        anchors.centerIn: parent
                        spacing: 8
                        Icon { anchors.verticalCenter: parent.verticalCenter; name: "crop_free"; color: Theme.textSoft; font.pixelSize: Theme.fsTitle }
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
                    Behavior on opacity { NumberAnimation { duration: Theme.ms(160) } }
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
                    NotchBars {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        opacity: Cava.playing ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Theme.ms(250) } }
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
        mask: Region { item: right.hitItem }
        // Pinned (click / keybind / IPC) or on one of its pages: Esc goes back or closes, a click
        // outside closes. The power page also takes arrow keys / Enter, and the Wi-Fi page needs
        // keys for its password prompt even when hover opened the popup.
        readonly property bool grabbing: (right.pinnedHere || Popups.detail !== "")
            && Hyprland.focusedMonitor?.name === root.screen?.name
        WlrLayershell.keyboardFocus: grabbing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        HyprlandFocusGrab {
            windows: [statusWindow]
            active: statusWindow.grabbing
            onCleared: Popups.close()
        }

        PwObjectTracker { objects: [Pipewire.defaultAudioSink] }
        Binding { target: Popups; property: "rightExtent"; value: right.height }

        Notch {
            id: right
            anchors.right: parent.right
            side: "right"
            popupName: "status"
            // Esc when no control inside (e.g. the power page) handles it first: back, then close.
            focus: true
            Keys.onEscapePressed: { if (Popups.detail !== "") Popups.detail = ""; else Popups.close() }
            screenName: root.screen?.name ?? ""
            hoverOpens: Prefs.bar.statusHover
            collapsedWidth: 168
            expandedWidth: 400
            keepLaidOut: true

            // Pinned to the right edge at its own width: while the notch grows for a new badge
            // (caps lock), the existing badges stay put and the notch just extends to the left.
            header: RowLayout {
                anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
                spacing: 12
                Icon { visible: Keyboard.caps; name: "keyboard_capslock"; filled: true; color: Theme.accent }
                Text {
                    visible: Keyboard.multi && Prefs.bar.keyboardLayout
                    text: Keyboard.code
                    color: Theme.text
                    font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                }
                // Settings › Bar › Right pill
                Icon { visible: Prefs.bar.wifi; name: Networking.wifiEnabled ? "wifi" : "wifi_off" }
                Icon {
                    visible: Prefs.bar.bluetooth
                    name: !(Bluetooth.defaultAdapter?.enabled ?? false) ? "bluetooth_disabled"
                        : Bluetooth.devices.values.some(d => d.connected) ? "bluetooth_connected" : "bluetooth"
                }
                // Settings › Bluetooth › Show device battery in the right pill
                Text {
                    visible: Prefs.bar.bluetooth && Prefs.bluetooth.batteryInBar && Bt.lowestBattery >= 0
                    Layout.leftMargin: -8
                    text: Bt.lowestBattery
                    color: Bt.lowestBattery <= 15 ? Theme.attentionText : Theme.text
                    font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                }
                Icon {
                    visible: Prefs.bar.volume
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
                        visible: Prefs.bar.batteryPercent
                        text: Math.round(battery.frac * 100)
                        color: Theme.text
                        font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                    }
                }
            }
            popup: StatusPopup {
                shown: right.shown
                screenName: root.screen?.name ?? ""
                maxPageHeight: Math.max(300, (root.screen?.height ?? 1080) - 200)
            }
        }
    }
}
