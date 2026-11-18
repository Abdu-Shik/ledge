import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Networking
import Quickshell.Bluetooth
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: root
    width: parent.width
    spacing: 12

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.audio && n.isSink && !n.isStream)
    PwObjectTracker { objects: [root.sink].concat(root.sinks) }
    property bool devicesOpen: false
    property bool powerOpen: false
    // Back to the tile grid whenever the popup closes.
    onVisibleChanged: if (!visible) Popups.detail = ""

    component Toggle: Rectangle {
        id: t
        property string icon
        property string title
        property string subtitle
        property bool on: false
        property bool tappable: true
        property bool expandable: false
        property bool expanded: false
        signal toggled()
        signal expandToggled()

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: 52
        radius: 14
        color: on ? Theme.accent : Theme.surface
        opacity: enabled ? 1 : 0.4

        RowLayout {
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            spacing: 10
            Icon { name: t.icon; color: t.on ? Theme.accentInk : Theme.text; font.pixelSize: Theme.fsIcon }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: t.title
                    color: t.on ? Theme.accentInk : Theme.text
                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: t.subtitle
                    color: t.on ? Theme.accentInkMuted : Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fsBody }
                }
            }
        }
        // Chevron opens the detail list; the rest of the tile toggles.
        Rectangle {
            visible: t.expandable
            anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
            width: 36
            radius: 14
            color: chevHover.hovered ? Qt.rgba(0, 0, 0, 0.12) : "transparent"
            Icon {
                anchors.centerIn: parent
                name: "chevron_right"
                color: t.on ? Theme.accentInk : Theme.muted
                font.pixelSize: Theme.fsTitle
            }
            HoverHandler { id: chevHover }
            TapHandler { onTapped: t.expandToggled() }
        }
        TapHandler {
            enabled: t.tappable
            onTapped: (p) => { if (!t.expandable || p.position.x < t.width - 36) t.toggled() }
        }
    }

    function deviceName(n) {
        if (!n) return "No output"
        return n.description || n.nickname || n.name
    }

    readonly property var wifiNet: {
        for (const d of Networking.devices.values) {
            if (!d.networks) continue
            const n = d.networks.values.find(n => n.connected)
            if (n) return n
        }
        return null
    }
    readonly property int btConnected: Bluetooth.devices.values.filter(d => d.connected).length

    // "Extend · 2 screens", "Mirror · 2 screens" or "Single screen".
    readonly property string displaysSubtitle: {
        const mons = Hyprland.monitors.values
        if (mons.length <= 1) return "Single screen"
        const mirrored = mons.some(m => (m.lastIpcObject?.mirrorOf ?? "none") !== "none")
        return (mirrored ? "Mirror" : "Extend") + " · " + mons.length + " screens"
    }

    readonly property string profileName: {
        switch (PowerProfiles.profile) {
        case PowerProfile.Performance: return "Performance"
        case PowerProfile.PowerSaver: return "Power saver"
        default: return "Balanced"
        }
    }

    // Quick toggles
    GridLayout {
        visible: Popups.detail === ""
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 8
        rowSpacing: 8

        Toggle {
            icon: Networking.wifiEnabled ? "wifi" : "wifi_off"
            title: "Wi-Fi"
            subtitle: !Networking.wifiEnabled ? "Off" : (root.wifiNet ? root.wifiNet.name : "Not connected")
            on: Networking.wifiEnabled
            expandable: true
            expanded: Popups.detail === "wifi"
            onExpandToggled: Popups.detail = expanded ? "" : "wifi"
            onToggled: Networking.wifiEnabled = !Networking.wifiEnabled
        }
        Toggle {
            readonly property var adapter: Bluetooth.defaultAdapter
            icon: adapter?.enabled ? "bluetooth" : "bluetooth_disabled"
            title: "Bluetooth"
            subtitle: !adapter ? "No adapter" : (!adapter.enabled ? "Off" : (root.btConnected > 0 ? root.btConnected + " connected" : "On"))
            on: adapter?.enabled ?? false
            enabled: adapter !== null
            expandable: true
            expanded: Popups.detail === "bluetooth"
            onExpandToggled: Popups.detail = expanded ? "" : "bluetooth"
            onToggled: adapter.enabled = !adapter.enabled
        }
        Toggle {
            icon: Notifs.quiet ? "notifications_off" : "notifications"
            title: "Do not disturb"
            subtitle: Notifs.dnd ? "On" : (Share.active ? "Auto while sharing" : "Off")
            on: Notifs.quiet
            onToggled: Notifs.dnd = !Notifs.dnd
        }
        Toggle {
            icon: NightLight.on ? "nightlight" : "light_mode"
            title: "Night light"
            subtitle: NightLight.on ? "On · " + NightLight.temperature + " K" : "Off"
            on: NightLight.on
            onToggled: NightLight.toggle()
        }
        Toggle {
            readonly property bool hasPerf: PowerProfiles.hasPerformanceProfile
            icon: "speed"
            title: "Power profile"
            subtitle: root.profileName
            on: PowerProfiles.profile !== PowerProfile.Balanced
            onToggled: {
                const p = PowerProfiles.profile
                if (p === PowerProfile.PowerSaver) PowerProfiles.profile = PowerProfile.Balanced
                else if (p === PowerProfile.Balanced) PowerProfiles.profile = hasPerf ? PowerProfile.Performance : PowerProfile.PowerSaver
                else PowerProfiles.profile = PowerProfile.PowerSaver
            }
        }
        Toggle {
            icon: "desktop_windows"
            title: "Displays"
            subtitle: root.displaysSubtitle
            onToggled: Popups.toggle("settings")
        }
    }

    // Drill-down page for Wi-Fi / Bluetooth: replaces the tiles until Back is pressed.
    ColumnLayout {
        visible: Popups.detail !== ""
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.preferredHeight: 36
                Layout.preferredWidth: backRow.implicitWidth + 20
                radius: 18
                color: backHover.hovered ? Theme.surface2 : Theme.surface
                RowLayout {
                    id: backRow
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 8 }
                    spacing: 4
                    Icon { name: "chevron_left"; font.pixelSize: Theme.fsIcon }
                    Text {
                        text: Popups.detail === "wifi" ? "Wi-Fi" : "Bluetooth"
                        color: Theme.text
                        font { family: Theme.font; pixelSize: Theme.fsLead; weight: Font.DemiBold }
                    }
                }
                HoverHandler { id: backHover }
                TapHandler { onTapped: Popups.detail = "" }
            }

            Item { Layout.fillWidth: true }

            // On/off switch for the radio
            Rectangle {
                id: sw
                readonly property bool isWifi: Popups.detail === "wifi"
                readonly property bool on: isWifi ? Networking.wifiEnabled : (Bluetooth.defaultAdapter?.enabled ?? false)
                enabled: isWifi || Bluetooth.defaultAdapter !== null
                opacity: enabled ? 1 : 0.4
                Layout.preferredWidth: 44
                Layout.preferredHeight: 26
                radius: 13
                color: on ? Theme.accent : Theme.track
                Behavior on color { ColorAnimation { duration: 120 } }

                Rectangle {
                    width: 20; height: 20; radius: 10
                    anchors.verticalCenter: parent.verticalCenter
                    x: sw.on ? parent.width - width - 3 : 3
                    color: sw.on ? Theme.accentInk : Theme.text
                    Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }
                TapHandler {
                    onTapped: {
                        if (sw.isWifi) Networking.wifiEnabled = !Networking.wifiEnabled
                        else Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(detailBody.implicitHeight, 150) + 16
            radius: 14
            color: Theme.surface
            clip: true

            Item {
                id: detailBody
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
                implicitHeight: Popups.detail === "wifi" ? wifi.implicitHeight : bt.implicitHeight
                WifiList { id: wifi; width: parent.width; visible: Popups.detail === "wifi" }
                BluetoothList { id: bt; width: parent.width; visible: Popups.detail === "bluetooth" }
            }
        }
    }

    // Volume + brightness
    Rectangle {
        visible: Popups.detail === ""
        Layout.fillWidth: true
        Layout.preferredHeight: levels.implicitHeight + 24
        radius: 14
        color: Theme.surface
        clip: true
        Behavior on Layout.preferredHeight { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

        ColumnLayout {
            id: levels
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 12

            // Output volume, with the device picker on the right
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Icon {
                    name: (root.sink?.audio.muted ?? false) ? "volume_off" : "volume_up"
                    TapHandler { onTapped: if (root.sink) root.sink.audio.muted = !root.sink.audio.muted }
                }
                LevelBar {
                    Layout.fillWidth: true
                    value: Math.min(1, root.sink?.audio.volume ?? 0)
                    onMoved: v => { if (root.sink) root.sink.audio.volume = v }
                }
                Rectangle {
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: Math.min(deviceLabel.implicitWidth + 36, 150)
                    radius: 8
                    color: Theme.surface3
                    RowLayout {
                        anchors { fill: parent; leftMargin: 8; rightMargin: 4 }
                        spacing: 2
                        Text {
                            id: deviceLabel
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: root.deviceName(root.sink)
                            color: Theme.text
                            font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium }
                        }
                        Icon {
                            name: root.devicesOpen ? "expand_less" : "expand_more"
                            color: Theme.muted
                            font.pixelSize: Theme.fsTitle
                        }
                    }
                    TapHandler { onTapped: root.devicesOpen = !root.devicesOpen }
                }
            }

            // Output device list (only while open)
            Repeater {
                model: root.devicesOpen ? root.sinks : []

                Rectangle {
                    required property var modelData
                    readonly property bool current: modelData.id === root.sink?.id
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: 10
                    color: rowHover.hovered ? Qt.rgba(1, 1, 1, 0.05) : "transparent"

                    HoverHandler { id: rowHover }
                    TapHandler {
                        onTapped: {
                            Pipewire.preferredDefaultAudioSink = parent.modelData
                            root.devicesOpen = false
                        }
                    }
                    RowLayout {
                        anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                        spacing: 10
                        Icon {
                            name: parent.parent.current ? "check" : ""
                            color: Theme.accent
                            Layout.preferredWidth: 16
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.deviceName(parent.parent.modelData)
                            elide: Text.ElideRight
                            color: parent.parent.current ? Theme.accent : Theme.text
                            font { family: Theme.font; pixelSize: Theme.fsLabel }
                        }
                    }
                }
            }

            // Brightness
            RowLayout {
                visible: Brightness.available
                Layout.fillWidth: true
                spacing: 10
                Icon { name: Brightness.level < 0.5 ? "brightness_5" : "brightness_7" }
                LevelBar {
                    Layout.fillWidth: true
                    value: Brightness.level
                    onMoved: v => Brightness.set(v)
                    onScrolled: d => Brightness.set(Brightness.level + d * 0.05)
                }
                Text {
                    Layout.preferredWidth: 64
                    horizontalAlignment: Text.AlignRight
                    text: "Built-in"
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fsBody }
                }
            }
        }
    }

    // Footer: battery · profile, lock, power
    RowLayout {
        visible: Popups.detail === ""
        Layout.fillWidth: true
        spacing: 6

        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: {
                const d = UPower.displayDevice
                const parts = []
                if (d?.isPresent) {
                    const pct = Math.round(d.percentage <= 1 ? d.percentage * 100 : d.percentage)
                    parts.push(pct + "%")
                    const secs = UPower.onBattery ? d.timeToEmpty : d.timeToFull
                    if (secs > 0) {
                        const h = Math.floor(secs / 3600), m = Math.round((secs % 3600) / 60)
                        parts.push((h > 0 ? h + " h " : "") + m + " min")
                    }
                }
                parts.push(root.profileName)
                return parts.join(" · ")
            }
            color: Theme.muted
            font { family: Theme.font; pixelSize: Theme.fsBody }
        }
        SessionButton { icon: "lock"; label: "Lock"; onActivated: Session.lock() }
        SessionButton { icon: "power_settings_new"; label: "Power menu"; onActivated: root.powerOpen = !root.powerOpen }
    }

    // Power menu: expands under the footer. Each action needs a second click.
    RowLayout {
        visible: root.powerOpen && Popups.detail === ""
        Layout.fillWidth: true
        spacing: 6
        Text {
            Layout.fillWidth: true
            text: Session.dev ? "dev: actions only logged" : ""
            color: Theme.attention
            font { family: Theme.font; pixelSize: Theme.fsCaption }
        }
        SessionButton { icon: "bedtime"; label: "Suspend"; confirm: true; onActivated: Session.suspend() }
        SessionButton { icon: "restart_alt"; label: "Restart"; confirm: true; onActivated: Session.reboot() }
        SessionButton { icon: "power_settings_new"; label: "Shut down"; confirm: true; onActivated: Session.shutdown() }
    }
}
