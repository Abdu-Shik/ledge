pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Audio spectrum from cava: `bars` values in 0..1, updated ~30 times a second.
Singleton {
    id: root

    readonly property int bars: 6   // cava needs an even count (stereo)
    property var values: Array(bars).fill(0)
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

    Timer { id: hold; interval: 1500; onTriggered: root.playing = false }

    Process {
        running: true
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
        onExited: code => { if (code !== 0) root.available = false }
    }
}
