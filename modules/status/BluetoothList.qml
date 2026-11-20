import Quickshell.Bluetooth
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config

// Bluetooth device list for the quick-settings popup: tap to connect / disconnect, unpaired
// devices pair first. Discovery runs only while visible.
ColumnLayout {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    // Connected first, then paired, then the rest; unnamed devices are hidden.
    readonly property var devs: {
        if (!adapter) return []
        return adapter.devices.values
            .filter(d => d.name && d.name !== d.address.replace(/:/g, "-"))
            .sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || a.name.localeCompare(b.name))
    }

    spacing: 4
    onVisibleChanged: if (adapter && adapter.enabled) adapter.discovering = visible
    Component.onDestruction: if (adapter) adapter.discovering = false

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

    Text {
        visible: !root.adapter
        text: "No Bluetooth adapter"
        color: Theme.muted
        font { family: Theme.font; pixelSize: Theme.fsLabel }
    }
    Text {
        visible: root.adapter && !root.adapter.enabled
        text: "Bluetooth is off"
        color: Theme.muted
        font { family: Theme.font; pixelSize: Theme.fsLabel }
    }
    Text {
        visible: root.adapter && root.adapter.enabled && root.devs.length === 0
        text: "Searching…"
        color: Theme.muted
        font { family: Theme.font; pixelSize: Theme.fsLabel }
    }

    Repeater {
        model: root.adapter?.enabled ? root.devs.slice(0, 8) : []

        Rectangle {
            id: row
            required property var modelData
            readonly property bool busy: modelData.pairing || modelData.state === BluetoothDeviceState.Connecting
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            radius: 10
            color: hover.hovered ? Theme.surface2 : "transparent"

            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: root.activate(row.modelData) }

            RowLayout {
                anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                spacing: 10
                Icon {
                    name: root.iconFor(row.modelData)
                    color: row.modelData.connected ? Theme.accent : Theme.text
                }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: row.modelData.name
                    color: row.modelData.connected ? Theme.accent : Theme.text
                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: row.modelData.connected ? Font.DemiBold : Font.Normal }
                }
                Text {
                    visible: text !== ""
                    text: row.busy ? (row.modelData.pairing ? "Pairing…" : "Connecting…")
                        : (row.modelData.connected
                            ? (row.modelData.batteryAvailable ? Math.round(row.modelData.battery * (row.modelData.battery <= 1 ? 100 : 1)) + "%" : "Connected")
                            : (row.modelData.paired ? "Paired" : ""))
                    color: Theme.muted
                    font { family: Theme.fontNum; pixelSize: Theme.fsCaption }
                }
                Icon {
                    visible: row.modelData.paired && !row.modelData.connected
                    name: "delete"
                    color: forgetHover.hovered ? Theme.error : Theme.muted
                    font.pixelSize: Theme.fsTitle
                    HoverHandler { id: forgetHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: row.modelData.forget() }
                }
            }
        }
    }
}
