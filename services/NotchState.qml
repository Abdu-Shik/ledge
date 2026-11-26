pragma Singleton
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import QtQuick
import qs.config

// What the closed centre notch shows besides the clock.
//
// Transient states take the whole notch for about 2 s, then the persistent state returns; a new
// one replaces the current one, nothing is queued:
//   "osd"     volume / brightness (from Osd; caps lock is a badge in the right notch)
//   "device"  a Bluetooth device connected
//
// Persistent indicators, highest priority first (recording itself replaces the clock):
//   "share"     screen shared (orange dot), never dropped
//   "audio"     something playing
//   "charging"  plugged in and charging
// The left and right slots take the first two; the rest only show in the open island. One that
// stops is held 1.5 s (Settings › Island › Hold time) so the slots do not rearrange on brief pauses.
Singleton {
    id: root

    property string flash: ""

    // --- Transient: OSD --------------------------------------------------------------------
    function osdChanged() {
        // Caps lock shows as a badge in the right notch, not as a centre flash.
        if (Osd.visible && Osd.kind !== "caps") flash = "osd"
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

    // Settings › Island › Hold time (0 = drop at once).
    readonly property int hold: Prefs.island.holdTime
    onAudioLiveChanged: if (audioLive) { audio = true; audioHold.stop() } else if (hold > 0) audioHold.restart(); else audio = false
    onChargingLiveChanged: if (chargingLive) { charging = true; chargingHold.stop() } else if (hold > 0) chargingHold.restart(); else charging = false
    Timer { id: audioHold; interval: root.hold; onTriggered: root.audio = false }
    Timer { id: chargingHold; interval: root.hold; onTriggered: root.charging = false }
    Component.onCompleted: { audio = audioLive; charging = chargingLive }

    // Audio and charging can be turned off in Settings › Island › Closed notch; sharing cannot.
    readonly property var items: [
        Share.active ? "share" : "",
        audio && Prefs.island.audioBars ? "audio" : "",
        charging && Prefs.island.charging ? "charging" : ""
    ].filter(k => k !== "")
    readonly property string left: items[0] ?? ""
    readonly property string right: items[1] ?? ""
}
