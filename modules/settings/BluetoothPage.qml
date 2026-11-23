import Quickshell
import Quickshell.Bluetooth
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.services

// Settings › Bluetooth: the adapter, paired devices, nearby devices to pair, and what the shell
// does with them (Bt). Talks to BlueZ through Quickshell.Bluetooth.
SettingsPage {
    id: page
    title: "Bluetooth"
    description: "Paired devices and pairing. Talks to BlueZ."

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool on: adapter?.enabled ?? false
    // Unnamed devices (BlueZ shows their address as the name) are hidden.
    readonly property var named: (adapter?.devices.values ?? [])
        .filter(d => d.name && d.name !== d.address.replace(/:/g, "-"))
    readonly property var paired: named.filter(d => d.paired)
        .sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name))
    readonly property var nearby: named.filter(d => !d.paired)
        .sort((a, b) => a.name.localeCompare(b.name))

    // Discovery and visibility only while this page is on screen.
    readonly property bool active: visible && on
    property bool discoverable: false
    onActiveChanged: apply()
    onDiscoverableChanged: apply()
    function apply() {
        if (!adapter) return
        // Only on a change: asking BlueZ to start discovery twice fails ("already in progress").
        if (adapter.discovering !== active) adapter.discovering = active
        if (adapter.discoverable !== (active && discoverable)) adapter.discoverable = active && discoverable
    }
    Component.onCompleted: apply()
    Component.onDestruction: if (adapter) { adapter.discovering = false; adapter.discoverable = false }

    // "Remove…" asks for a second tap within 4 s.
    property bool confirmRemove: false
    Timer { id: removeTimeout; interval: 4000; onTriggered: page.confirmRemove = false }

    function stateText(d) {
        if (d.pairing) return " · Pairing…"
        if (d.state === BluetoothDeviceState.Connecting) return " · Connecting…"
        if (d.state === BluetoothDeviceState.Disconnecting) return " · Disconnecting…"
        return d.connected ? " · Connected" : d.paired ? " · Saved" : ""
    }
    function describe(d) {
        const b = Bt.battery(d)
        return Bt.kind(d) + (b ? " · " + b : "") + stateText(d)
    }

    SettingHeading { text: "Adapter" }

    SettingRow {
        label: "Bluetooth"
        description: !page.adapter ? "No Bluetooth adapter found." : "Off also disconnects every device."
        Switch {
            visible: !!page.adapter
            on: page.on
            onToggled: page.adapter.enabled = !on
        }
    }

    SettingRow {
        visible: !!page.adapter
        label: "Discoverable"
        description: "Visible to other devices only while this page is open."
            + (page.adapter && page.adapter.name ? " Shows as " + page.adapter.name + "." : "")
        Switch {
            on: page.discoverable && page.on
            onToggled: if (page.on) page.discoverable = !page.discoverable
        }
    }

    SettingHeading { text: "Paired devices" }

    SettingRow {
        visible: !page.on || page.paired.length === 0
        label: !page.on ? "Bluetooth is off" : "No paired devices"
    }

    Repeater {
        model: page.on ? page.paired : []

        SettingRow {
            id: dev
            required property var modelData
            dot: modelData.connected ? Theme.accent : Theme.dim
            label: modelData.name
            description: page.describe(modelData)
            PillButton {
                visible: !dev.modelData.connected
                text: "Forget"
                onActivated: dev.modelData.forget()
            }
            PillButton {
                text: dev.modelData.connected ? "Disconnect" : "Connect"
                onActivated: dev.modelData.connected ? dev.modelData.disconnect() : dev.modelData.connect()
            }
        }
    }

    SettingHeading { text: "Nearby" }

    SettingRow {
        visible: !page.on || page.nearby.length === 0
        label: !page.on ? "Turn Bluetooth on to scan" : "Searching…"
    }

    Repeater {
        model: page.on ? page.nearby : []

        SettingRow {
            id: near
            required property var modelData
            dot: Theme.dim
            label: modelData.name
            description: page.describe(modelData)
            PillButton {
                text: near.modelData.pairing ? "Cancel" : "Pair"
                onActivated: {
                    if (near.modelData.pairing) { near.modelData.cancelPair(); return }
                    // Trusted devices may reconnect by themselves later.
                    near.modelData.trusted = true
                    near.modelData.pair()
                }
            }
        }
    }

    SettingHeading { text: "Shell" }

    SettingRow {
        label: "Show device battery in the right pill"
        description: "Lowest battery of the connected devices."
        Switch {
            on: Prefs.bluetooth.batteryInBar
            onToggled: Prefs.bluetooth.batteryInBar = !on
        }
    }

    SettingRow {
        label: "Reconnect the last devices on wake"
        description: "Devices that were connected when the system went to sleep."
        Switch {
            on: Prefs.bluetooth.reconnectOnWake
            onToggled: Prefs.bluetooth.reconnectOnWake = !on
        }
    }

    SettingRow {
        label: "Switch audio to headphones when they connect"
        description: "Makes a Bluetooth headset or speaker the default output."
        Switch {
            on: Prefs.bluetooth.audioToHeadphones
            onToggled: Prefs.bluetooth.audioToHeadphones = !on
        }
    }

    SettingRow {
        visible: page.paired.length > 0
        label: "Remove all paired devices"
        description: page.confirmRemove ? "Tap again to remove " + page.paired.length + " device" + (page.paired.length === 1 ? "" : "s") + "."
            : "You will need to pair them again."
        PillButton {
            text: page.confirmRemove ? "Remove all" : "Remove…"
            onActivated: {
                if (!page.confirmRemove) { page.confirmRemove = true; removeTimeout.restart(); return }
                page.confirmRemove = false
                Bt.forgetAll()
            }
        }
    }
}
