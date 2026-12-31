pragma Singleton
import Quickshell
import Quickshell.Services.Pipewire
import QtQuick

// Audio devices and playing apps for quick settings, with short names for them.
Singleton {
    id: root
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.audio && n.isSink && !n.isStream)
    readonly property var sources: Pipewire.nodes.values.filter(n => n.audio && !n.isSink && !n.isStream)
    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream && n.audio
        && n.properties["media.class"] === "Stream/Output/Audio")
    PwObjectTracker { objects: [root.sink, root.source].concat(root.sinks, root.sources, root.streams).filter(n => n) }

    function bluetooth(n) { return (n?.name ?? "").startsWith("bluez_") }
    function hdmi(n) { return /hdmi|displayport/i.test((n?.name ?? "") + " " + (n?.description ?? "")) }
    function builtIn(n) { return !hdmi(n) && /^Built-in Audio/.test(n?.description ?? "") }

    // "Built-in Audio Analog Stereo" -> "Built-in speakers"; other names lose the profile at the end.
    function label(n) {
        if (!n) return "No device"
        if (builtIn(n)) return n.isSink ? "Built-in speakers" : "Built-in microphone"
        const full = n.description || n.nickname || n.name
        return full.replace(/\s+(Analog|Digital|Pro|Mono|Stereo|Surround)(\s+(Stereo|Mono|Surround.*|\(.*\)))*(\s+[\d.]+)?$/, "") || full
    }
    function where(n) {
        return bluetooth(n) ? "Bluetooth" : hdmi(n) ? "Monitor" : builtIn(n) ? "This computer"
            : /usb/i.test(n?.name ?? "") ? "USB" : ""
    }
    function icon(n) {
        if (n && !n.isSink) return bluetooth(n) ? "headset_mic" : "mic"
        return bluetooth(n) ? "headphones" : hdmi(n) ? "tv" : "speaker"
    }
    function appName(n) {
        return n.properties["application.name"] || n.nickname || n.description || n.name
    }
}
