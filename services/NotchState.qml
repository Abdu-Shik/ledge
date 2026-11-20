pragma Singleton
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import QtQuick

// What the closed centre notch shows besides the clock.
//
// Transient states take the whole notch for about 2 s, then the persistent state returns; a new
// one replaces the current one, nothing is queued:
//   "osd"     volume / brightness / caps lock (from Osd)
//   "device"  a Bluetooth device connected
//
// Persistent indicators, highest priority first (recording itself replaces the clock):
//   "share"     screen shared (orange dot), never dropped
//   "audio"     something playing
//   "charging"  plugged in and charging
// The left and right slots take the first two; the rest only show in the open island. One that
// stops is held 1.5 s so the slots do not rearrange on brief pauses.
Singleton {
    id: root

    property string flash: ""

    // --- Transient: OSD --------------------------------------------------------------------
    function osdChanged() {
        if (Osd.visible) flash = "osd"
        else if (flash === "osd") flash = ""
    }
    Connections {
        target: Osd
        function onVisibleChanged() { root.osdChanged() }
        function onLevelChanged() { root.osdChanged() }
        function onMutedChanged() { root.osdChanged() }
        function onKindChanged() { root.osdChanged() }
        function onCapsOnChanged() { root.osdChanged() }
    }

    // --- Transient: device connected ---------------------------------------------------------
    property string deviceName: ""
    property string deviceIcon: "bluetooth"
    property int deviceBattery: -1

    function deviceIconFor(icon) {
        icon = icon ?? ""
        if (icon.startsWith("audio-head")) return "headphones"
        if (icon.startsWith("audio")) return "speaker"
        if (icon === "input-mouse") return "mouse"
        if (icon === "input-keyboard") return "keyboard"
        if (icon === "input-gaming") return "sports_esports"
        if (icon.startsWith("phone")) return "smartphone"
        return "bluetooth"
    }

    function deviceConnected(d) {
        deviceName = d.name || d.deviceName || "Device"
        deviceIcon = deviceIconFor(d.icon)
        deviceBattery = d.batteryAvailable ? Math.round(d.battery * (d.battery <= 1 ? 100 : 1)) : -1
        flash = "device"
        deviceTimer.restart()
    }
    Timer { id: deviceTimer; interval: 2500; onTriggered: if (root.flash === "device") root.flash = "" }

    // Devices already connected at startup are not news.
    property bool armed: false
    Timer { running: true; interval: 3000; onTriggered: root.armed = true }
    Instantiator {
        model: Bluetooth.devices
        delegate: Connections {
            required property var modelData
            target: modelData
            function onConnectedChanged() { if (root.armed && modelData.connected) root.deviceConnected(modelData) }
        }
    }

    // --- Persistent --------------------------------------------------------------------------
    readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? null
    // Player for media widgets: the one playing, else a paused one that still has a track.
    // Browsers keep a stopped, empty player registered after the tab with media closes.
    readonly property var media: player ?? Mpris.players.values.find(p =>
        p.playbackState === MprisPlaybackState.Paused && (p.trackTitle ?? "") !== "") ?? null
    readonly property bool audioLive: player !== null
    readonly property bool chargingLive: (UPower.displayDevice?.isPresent ?? false)
        && UPower.displayDevice.state === UPowerDeviceState.Charging
    readonly property real battery: {
        const p = UPower.displayDevice?.percentage ?? 0
        return p <= 1 ? p : p / 100
    }

    property bool audio: false
    property bool charging: false
    // Last playing track, so the slot keeps its title during the hold.
    property string track: ""
    onPlayerChanged: if (player) track = player.trackTitle || player.identity || ""
    Connections {
        target: root.player
        function onTrackTitleChanged() { root.track = root.player.trackTitle || root.player.identity || "" }
    }

    onAudioLiveChanged: if (audioLive) { audio = true; audioHold.stop() } else audioHold.restart()
    onChargingLiveChanged: if (chargingLive) { charging = true; chargingHold.stop() } else chargingHold.restart()
    Timer { id: audioHold; interval: 1500; onTriggered: root.audio = false }
    Timer { id: chargingHold; interval: 1500; onTriggered: root.charging = false }
    Component.onCompleted: { audio = audioLive; charging = chargingLive }

    readonly property var items: [
        Share.active ? "share" : "",
        audio ? "audio" : "",
        charging ? "charging" : ""
    ].filter(k => k !== "")
    readonly property string left: items[0] ?? ""
    readonly property string right: items[1] ?? ""
}
