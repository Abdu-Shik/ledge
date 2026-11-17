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
    PwObjectTracker { objects: [root.sink] }

    readonly property var wifiNet: {
        for (const d of Networking.devices.values) {
            if (!d.networks) continue
            const n = d.networks.values.find(n => n.connected)
            if (n) return n
        }
        return null
    }
    readonly property int btConnected: Bluetooth.devices.values.filter(d => d.connected).length

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 8
        rowSpacing: 8

        Toggle {
            icon: Networking.wifiEnabled ? "wifi" : "wifi_off"
            title: "Wi-Fi"
            subtitle: !Networking.wifiEnabled ? "Off" : (root.wifiNet ? root.wifiNet.name : "Not connected")
            on: Networking.wifiEnabled
            onToggled: Networking.wifiEnabled = !Networking.wifiEnabled
        }
        Toggle {
            readonly property var adapter: Bluetooth.defaultAdapter
            icon: adapter?.enabled ? "bluetooth" : "bluetooth_disabled"
            title: "Bluetooth"
            subtitle: !adapter ? "No adapter" : (!adapter.enabled ? "Off" : (root.btConnected > 0 ? root.btConnected + " connected" : "On"))
            on: adapter?.enabled ?? false
            enabled: adapter !== null
            onToggled: adapter.enabled = !adapter.enabled
        }
        Toggle {
            icon: Notifs.dnd ? "notifications_off" : "notifications"
            title: "Do not disturb"
            subtitle: Notifs.dnd ? "On" : (Notifs.count > 0 ? Notifs.count + " notifications" : "Off")
            on: Notifs.dnd
            onToggled: Notifs.dnd = !Notifs.dnd
        }
    }

    // Volume
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 48
        radius: 14
        color: Theme.surface

        RowLayout {
            anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
            spacing: 12
            Icon {
                name: (root.sink?.audio.muted ?? false) ? "volume_off" : "volume_up"
                TapHandler { onTapped: if (root.sink) root.sink.audio.muted = !root.sink.audio.muted }
            }
            Rectangle {
                id: track
                Layout.fillWidth: true
                Layout.preferredHeight: 8
                radius: 4
                color: "#2f3238"
                Rectangle {
                    width: parent.width * Math.min(1, root.sink?.audio.volume ?? 0)
                    height: parent.height
                    radius: 4
                    color: Theme.accent
                }
                // Generous hit area around the thin track.
                MouseArea {
                    anchors { fill: parent; topMargin: -10; bottomMargin: -10 }
                    function setFromX(x) {
                        if (root.sink) root.sink.audio.volume = Math.max(0, Math.min(1, x / width))
                    }
                    onPressed: mouse => setFromX(mouse.x)
                    onPositionChanged: mouse => { if (pressed) setFromX(mouse.x) }
                }
            }
            Text {
                Layout.preferredWidth: 30
                horizontalAlignment: Text.AlignRight
                text: Math.round((root.sink?.audio.volume ?? 0) * 100)
                color: Theme.muted
                font { family: Theme.fontNum; pixelSize: 12 }
            }
        }
    }

    // Brightness
    Rectangle {
        visible: Brightness.available
        Layout.fillWidth: true
        Layout.preferredHeight: 48
        radius: 14
        color: Theme.surface

        RowLayout {
            anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
            spacing: 12
            Icon { name: Brightness.level < 0.5 ? "brightness_5" : "brightness_7" }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 8
                radius: 4
                color: "#2f3238"
                Rectangle {
                    width: parent.width * Brightness.level
                    height: parent.height
                    radius: 4
                    color: Theme.accent
                }
                MouseArea {
                    anchors { fill: parent; topMargin: -10; bottomMargin: -10 }
                    onPressed: mouse => Brightness.set(mouse.x / width)
                    onPositionChanged: mouse => { if (pressed) Brightness.set(mouse.x / width) }
                    onWheel: wheel => Brightness.set(Brightness.level + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))
                }
            }
            Text {
                Layout.preferredWidth: 30
                horizontalAlignment: Text.AlignRight
                text: Math.round(Brightness.level * 100)
                color: Theme.muted
                font { family: Theme.fontNum; pixelSize: 12 }
            }
        }
    }

    // Output device picker
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.audio && n.isSink && !n.isStream)
    PwObjectTracker { objects: root.sinks }
    property bool devicesOpen: false

    function deviceName(n) {
        if (!n) return "No output"
        return n.description || n.nickname || n.name
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: devices.implicitHeight + 8
        radius: 14
        color: Theme.surface
        clip: true
        Behavior on Layout.preferredHeight { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

        ColumnLayout {
            id: devices
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 4 }
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                Layout.leftMargin: 10
                Layout.rightMargin: 10
                spacing: 12
                Icon { name: "speaker" }
                Text {
                    Layout.fillWidth: true
                    text: root.deviceName(root.sink)
                    elide: Text.ElideRight
                    color: Theme.text
                    font { family: Theme.font; pixelSize: 13 }
                }
                Icon {
                    name: root.devicesOpen ? "expand_less" : "expand_more"
                    color: Theme.muted
                }
                TapHandler { onTapped: root.devicesOpen = !root.devicesOpen }
            }

            Repeater {
                model: root.devicesOpen ? root.sinks : []

                Rectangle {
                    required property var modelData
                    readonly property bool current: modelData.id === root.sink?.id
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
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
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                        spacing: 12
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
                            font { family: Theme.font; pixelSize: 13 }
                        }
                    }
                }
            }
        }
    }

    // Battery
    Rectangle {
        visible: UPower.displayDevice?.isPresent ?? false
        Layout.fillWidth: true
        Layout.preferredHeight: 44
        radius: 14
        color: Theme.surface

        RowLayout {
            anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
            spacing: 12
            Icon { name: UPower.onBattery ? "battery_5_bar" : "battery_charging_full" }
            Text {
                Layout.fillWidth: true
                text: {
                    const d = UPower.displayDevice
                    if (!d) return ""
                    const pct = Math.round(d.percentage <= 1 ? d.percentage * 100 : d.percentage)
                    const secs = UPower.onBattery ? d.timeToEmpty : d.timeToFull
                    const h = Math.floor(secs / 3600), m = Math.round((secs % 3600) / 60)
                    return pct + "%" + (secs > 0 ? "  ·  " + (h > 0 ? h + " h " : "") + m + " min" : "")
                }
                color: Theme.text
                font { family: Theme.font; pixelSize: 13 }
            }
        }
    }

    // Session actions. Risky ones need a second click within 3 s.
    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            Layout.fillWidth: true
            text: Session.dev ? "dev: actions only logged" : ""
            color: Theme.attention
            font { family: Theme.font; pixelSize: 11 }
        }
        SessionButton { icon: "lock"; label: "Lock"; onActivated: Session.lock() }
        SessionButton { icon: "bedtime"; label: "Suspend"; confirm: true; onActivated: Session.suspend() }
        SessionButton { icon: "restart_alt"; label: "Restart"; confirm: true; onActivated: Session.reboot() }
        SessionButton { icon: "power_settings_new"; label: "Shut down"; confirm: true; onActivated: Session.shutdown() }
    }

    component Toggle: Rectangle {
        id: t
        property string icon
        property string title
        property string subtitle
        property bool on: false
        signal toggled()

        Layout.fillWidth: true
        Layout.preferredHeight: 54
        radius: 14
        color: on ? Theme.accent : Theme.surface
        opacity: enabled ? 1 : 0.4

        RowLayout {
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            spacing: 10
            Icon { name: t.icon; color: t.on ? "#0b120c" : Theme.text; font.pixelSize: 20 }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text {
                    text: t.title
                    color: t.on ? "#0b120c" : Theme.text
                    font { family: Theme.font; pixelSize: 13; weight: Font.DemiBold }
                }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: t.subtitle
                    color: t.on ? "#2a3a2b" : Theme.muted
                    font { family: Theme.font; pixelSize: 12 }
                }
            }
        }
        TapHandler { onTapped: t.toggled() }
    }
}
