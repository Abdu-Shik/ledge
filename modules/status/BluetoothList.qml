import Quickshell
import Quickshell.Bluetooth
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// Bluetooth devices for quick settings: own devices first, then nearby ones to pair. Click to
// connect or disconnect. Discovery is driven by Bt while the page is open.
ColumnLayout {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool on: adapter?.enabled ?? false
    // Unnamed devices (only an address) are hidden.
    readonly property var named: !on ? [] : adapter.devices.values.filter(d => d.name && d.name !== d.address.replace(/:/g, "-"))
    readonly property var mine: named.filter(d => d.paired || d.connected)
        .sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name))
    readonly property var nearby: named.filter(d => !d.paired && !d.connected)
        .sort((a, b) => a.name.localeCompare(b.name)).slice(0, 8)

    spacing: 12

    function iconFor(d) {
        const i = d.icon || ""
        if (i.includes("headset") || i.includes("headphone")) return "headphones"
        if (i.includes("audio")) return "speaker"
        if (i.includes("keyboard")) return "keyboard"
        if (i.includes("mouse")) return "mouse"
        if (i.includes("phone")) return "smartphone"
        if (i.includes("gaming")) return "sports_esports"
        return d.connected ? "bluetooth_connected" : "bluetooth"
    }
    function activate(d) {
        if (d.connected) d.disconnect()
        else if (d.paired) d.connect()
        else d.pair()
    }

    component Device: ListRow {
        required property var modelData
        icon: root.iconFor(modelData)
        title: modelData.name
        subtitle: modelData.pairing ? "Pairing…"
            : modelData.state === BluetoothDeviceState.Connecting ? "Connecting…"
            : modelData.connected ? "Connected" + (modelData.batteryAvailable ? ", " + Bt.battery(modelData) + " battery" : "")
            : modelData.paired ? "Paired" : "Click to pair"
        mark: modelData.connected ? "check" : ""
        removable: modelData.paired && !modelData.connected
        onActivated: root.activate(modelData)
        onRemoved: modelData.forget()
    }
    component Note: Text {
        Layout.fillWidth: true
        Layout.preferredHeight: 76
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: Theme.muted
        font { family: Theme.font; pixelSize: Theme.fsLabel }
    }

    Card {
        visible: !root.on
        Note { text: root.adapter ? "Turn Bluetooth on to see devices." : "No Bluetooth adapter" }
    }
    SectionLabel { visible: root.mine.length > 0; text: "My devices" }
    Card {
        visible: root.mine.length > 0
        Repeater { model: ScriptModel { values: root.mine } Device {} }
    }
    SectionLabel { visible: root.on; text: "Nearby" }
    Card {
        visible: root.on
        Note { visible: root.nearby.length === 0; text: "Looking for devices…" }
        Repeater { model: ScriptModel { values: root.nearby } Device {} }
    }
}
