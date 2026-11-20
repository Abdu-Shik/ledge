pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Audio spectrum from cava: `bars` values in 0..1, updated ~30 times a second.
Singleton {
    id: root

    readonly property int bars: 24  // cava needs an even count (stereo)
    property var values: Array(bars).fill(0)

    // `values` folded into `n` bars (each the mean of its share), for small spectrum widgets.
    function grouped(n) {
        const out = []
        const per = bars / n
        for (let i = 0; i < n; i++) {
            let sum = 0
            for (let j = Math.floor(i * per); j < Math.floor((i + 1) * per); j++) sum += values[j] ?? 0
            out.push(sum / Math.max(1, Math.floor((i + 1) * per) - Math.floor(i * per)))
        }
        return out
    }
    property bool available: true
    // True while there is sound; stays true for a short grace period after it stops so the
    // bars do not flicker between tracks.
    property bool playing: false

    readonly property string config: [
        "[general]", "bars = " + bars, "framerate = 30",
        "[input]", "method = pipewire", "source = auto",
        "[output]", "method = raw", "raw_target = /dev/stdout", "data_format = ascii",
        "ascii_max_range = 100", "bar_delimiter = 59", "frame_delimiter = 10",
        "[smoothing]", "noise_reduction = 60"
    ].join("\n")

    // cava only runs while some app has an un-paused audio stream, plus the grace period after.
    property bool streams: false
    readonly property bool wanted: streams || playing

    // Re-check on every PulseAudio/PipeWire sink-input event (debounced).
    Timer { id: recheck; interval: 250; onTriggered: if (!lister.running) lister.running = true }
    Process {
        running: true
        command: ["pactl", "subscribe"]
        stdout: SplitParser { onRead: line => { if (line.indexOf("sink-input") >= 0) recheck.restart() } }
        onExited: restartSub.start()
    }
    Timer { id: restartSub; interval: 3000; onTriggered: recheck.restart() }
    Process {
        id: lister
        command: ["pactl", "list", "sink-inputs"]
        stdout: StdioCollector {
            onStreamFinished: root.streams = /^\s*Corked: no/m.test(text)
        }
    }
    Component.onCompleted: recheck.start()

    Timer { id: hold; interval: 1500; onTriggered: root.playing = false }

    Process {
        running: root.wanted
        command: ["sh", "-c", "f=\"${XDG_RUNTIME_DIR:-/tmp}/ledge-cava.conf\"; printf '%s\\n' \"$1\" > \"$f\"; exec cava -p \"$f\"", "sh", root.config]
        stdout: SplitParser {
            onRead: line => {
                const v = line.split(";").filter(s => s !== "").map(s => Math.min(1, Number(s) / 100))
                if (v.length !== root.bars) return
                root.values = v
                if (Math.max(...v) >= 0.03) { root.playing = true; hold.stop() }
                else if (root.playing && !hold.running) hold.start()
            }
        }
        onExited: code => {
            if (code !== 0 && root.wanted) root.available = false
            // Stopped on purpose: forget the last frame.
            if (!root.wanted) { root.values = Array(root.bars).fill(0); root.playing = false }
        }
    }
}
