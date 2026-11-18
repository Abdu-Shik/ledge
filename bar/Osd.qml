pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import QtQuick

// On-screen display state. Volume reacts to PipeWire changes by itself; brightness has no event
// source, so bind keys call `qs ipc call osd brightness` after changing it.
Singleton {
    id: root

    property string kind: "volume"   // "volume" | "brightness" | "caps"
    property real level: 0           // 0..1
    property bool muted: false
    property bool visible: false

    readonly property var sink: Pipewire.defaultAudioSink
    property bool armed: false       // ignore the initial values PipeWire reports on startup

    readonly property string icon: {
        if (kind === "caps") return "keyboard_capslock"
        if (kind === "brightness") return level < 0.5 ? "brightness_5" : "brightness_7"
        if (muted || level <= 0) return "volume_off"
        return level < 0.4 ? "volume_down" : "volume_up"
    }

    function show() { visible = true; hideTimer.restart() }

    function showVolume() {
        if (!sink?.audio) return
        kind = "volume"
        level = Math.min(1, sink.audio.volume)
        muted = sink.audio.muted
        show()
    }

    property bool capsOn: false
    function showCaps(on) {
        kind = "caps"
        capsOn = on
        show()
    }

    // Brightness keys know the new level already; no need to read it back.
    function showBrightnessLevel(l) {
        kind = "brightness"
        level = l
        muted = false
        show()
    }

    function showBrightness() { brightness.running = true }

    PwObjectTracker { objects: [root.sink] }
    Timer { id: armTimer; running: true; interval: 1500; onTriggered: root.armed = true }
    Timer { id: hideTimer; interval: 1500; onTriggered: root.visible = false }

    Connections {
        target: root.sink?.audio ?? null
        function onVolumeChanged() { if (root.armed) root.showVolume() }
        function onMutedChanged() { if (root.armed) root.showVolume() }
    }
    // A new default sink (e.g. HDMI audio appearing) reports other values; do not flash for it.
    onSinkChanged: { armed = false; armTimer.restart() }

    Process {
        id: brightness
        command: ["brightnessctl", "-m"]
        stdout: StdioCollector {
            onStreamFinished: {
                // name,class,current,percent,max
                const pct = parseInt(text.split(",")[3])
                if (isNaN(pct)) return
                root.kind = "brightness"
                root.level = pct / 100
                root.muted = false
                root.show()
            }
        }
    }
}
