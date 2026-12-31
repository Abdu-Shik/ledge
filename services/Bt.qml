pragma Singleton
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import QtQuick
import qs.config

// Bluetooth behaviour the shell adds on top of BlueZ (Settings › Bluetooth › Shell): the lowest
// device battery for the right pill, reconnecting after sleep, and moving audio to headphones
// when they connect. Loaded at startup from shell.qml.
Singleton {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var connected: Bluetooth.devices.values.filter(d => d.connected)

    // 0–100, or -1 when no connected device reports a battery.
    readonly property int lowestBattery: {
        let low = -1
        for (const d of connected) {
            if (!d.batteryAvailable) continue
            const p = Math.round(d.battery <= 1 ? d.battery * 100 : d.battery)
            if (low < 0 || p < low) low = p
        }
        return low
    }

    function isAudio(d) {
        const i = d.icon || ""
        return i.includes("audio") || i.includes("headset") || i.includes("headphone")
    }
    // "Headphones · 80%": the kind of device and its battery, for device rows.
    function kind(d) {
        const i = d.icon || ""
        return i.includes("headset") || i.includes("headphone") ? "Headphones"
            : i.includes("audio") ? "Speaker"
            : i.includes("keyboard") ? "Keyboard"
            : i.includes("mouse") ? "Mouse"
            : i.includes("phone") ? "Phone"
            : i.includes("computer") ? "Computer"
            : i.includes("gaming") ? "Controller" : "Device"
    }
    function battery(d) {
        return d.batteryAvailable ? Math.round(d.battery <= 1 ? d.battery * 100 : d.battery) + "%" : ""
    }

    // --- Discovery while Settings › Bluetooth or the quick-settings Bluetooth page is open -----
    // Driven from here, not from the page: there is one window per screen, and each
    // page starting discovery itself makes BlueZ refuse the second request.
    readonly property bool pageOpen: Popups.pinned === "settings" && Popups.settingsPage === "bluetooth"
    property bool discoverableWanted: false
    readonly property bool scan: (pageOpen || Popups.detail === "bluetooth") && (adapter?.enabled ?? false)
    onScanChanged: applyScan()
    onDiscoverableWantedChanged: applyScan()
    function applyScan() {
        if (!adapter) return
        if (adapter.discovering !== scan) adapter.discovering = scan
        const vis = pageOpen && scan && discoverableWanted
        if (adapter.discoverable !== vis) adapter.discoverable = vis
        if (!pageOpen) discoverableWanted = false
    }

    // Settings › Bluetooth › Remove all paired devices.
    function forgetAll() {
        for (const d of Bluetooth.devices.values) if (d.paired) d.forget()
    }

    // --- Reconnect after sleep --------------------------------------------------------------
    // BlueZ leaves most devices for the device itself to reconnect; this asks once from our side
    // for the ones that were connected when the system went to sleep.
    property var beforeSleep: []
    Connections {
        target: Idle
        function onSleeping() { root.beforeSleep = root.connected.map(d => d.address) }
        function onResumed() { if (Prefs.bluetooth.reconnectOnWake && root.beforeSleep.length) reconnect.restart() }
    }
    Timer {
        id: reconnect
        interval: 3000 // the adapter needs a moment to come back after resume
        onTriggered: {
            if (!root.adapter?.enabled) return
            for (const d of Bluetooth.devices.values)
                if (root.beforeSleep.includes(d.address) && !d.connected && d.paired) d.connect()
            root.beforeSleep = []
        }
    }

    // --- Audio to headphones ----------------------------------------------------------------
    // When an audio device connects, its PipeWire sink appears a few seconds later as
    // bluez_output.<address with _>.*; make it the default once it does.
    property string audioAddress: ""
    Instantiator {
        model: Bluetooth.devices
        delegate: Connections {
            required property var modelData
            target: modelData
            function onConnectedChanged() {
                if (modelData.connected && Prefs.bluetooth.audioToHeadphones && root.isAudio(modelData)) {
                    root.audioAddress = modelData.address
                    sinkWait.tries = 0
                    sinkWait.restart()
                }
            }
        }
    }
    Timer {
        id: sinkWait
        property int tries: 0
        interval: 500
        repeat: true
        onTriggered: {
            const key = "bluez_output." + root.audioAddress.replace(/:/g, "_")
            const sink = Pipewire.nodes.values.find(n => n.isSink && !n.isStream && (n.name || "").startsWith(key))
            if (sink) { Pipewire.preferredDefaultAudioSink = sink; stop() }
            else if (++tries >= 30) stop()
        }
    }
}
