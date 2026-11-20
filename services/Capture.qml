pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

// Screenshots, screen recording and the colour picker, driven by `qs ipc call capture ...`
// (bind those to keys). Files go to ~/Pictures/Screenshots and ~/Videos/Recordings.
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property bool recording: recorder.running

    function stamp() { return Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss") }

    // mode: "region" | "screen" | "window"; copies to the clipboard and notifies with a preview.
    function screenshot(mode) {
        const geom = {
            region: 'g=$(slurp -d) || exit 0; set -- -g "$g"',
            window: 'g=$(hyprctl activewindow -j | jq -r \'select(.address != null) | "\\(.at[0]),\\(.at[1]) \\(.size[0])x\\(.size[1])"\') ; [ -n "$g" ] || exit 0; set -- -g "$g"',
            screen: 'set -- -o "$(hyprctl monitors -j | jq -r \'.[] | select(.focused) | .name\')"'
        }[mode]
        if (geom === undefined) return
        // Region: pick it with the shared selector so the notch shows "Drag to choose an area".
        if (mode === "region") {
            if (recording || selecting) return
            pickFor = "shot"; selecting = true; selector.running = true
            return
        }
        saveShot(geom)
    }
    // geom: shell snippet that sets the grim arguments ("set -- ...").
    function saveShot(geom) {
        const dir = home + "/Pictures/Screenshots"
        const file = dir + "/" + stamp() + ".png"
        Quickshell.execDetached(["sh", "-c", 'd="$1"; f="$2"; mkdir -p "$d"; ' + geom + '; grim "$@" "$f" && wl-copy < "$f" && notify-send -a Screenshot -i "$f" "Screenshot saved" "$f"', "_", dir, file])
    }

    function pickColor() {
        Quickshell.execDetached(["sh", "-c",
            'c=$(hyprpicker -a -n) && [ -n "$c" ] && notify-send -a "Color picker" "Copied $c" "Color copied to the clipboard"'])
    }

    // --- Recording -------------------------------------------------------------------------
    // mode: "region" | "screen" (the focused monitor; wf-recorder cannot pick one itself);
    // sound: also record what the speakers play (default sink monitor).
    property string recordFile: ""
    property bool selecting: false          // waiting for the region to be picked
    property string pickFor: "record"       // what the picked region is for: "record" | "shot"
    property bool pendingSound: false
    property string recordTarget: ""        // for the recording card: "the screen · eDP-1" / "an area"
    property bool recordSound: false
    // Region being recorded, in global logical pixels (empty while recording a whole screen).
    property var recordRegion: null          // { x, y, w, h }
    property real recordStart: 0            // ms since epoch
    property real now: Date.now()
    readonly property int elapsed: recording ? Math.max(0, Math.floor((now - recordStart) / 1000)) : 0
    // "m:ss", or "h:mm:ss" past the hour.
    readonly property string elapsedText: {
        const h = Math.floor(elapsed / 3600), m = Math.floor(elapsed % 3600 / 60), s = elapsed % 60
        const two = n => (n < 10 ? "0" : "") + n
        return h > 0 ? h + ":" + two(m) + ":" + two(s) : m + ":" + two(s)
    }

    function startRecording(mode, sound) {
        if (recording || selecting) return
        pendingSound = sound === true
        if (mode === "region") { pickFor = "record"; selecting = true; selector.running = true }
        else launchRecorder("")
    }
    // Record a known area ("x,y wxh", global logical pixels) without the picker.
    function recordArea(geom) {
        if (recording || selecting) return
        pendingSound = false
        launchRecorder(geom)
    }
    function launchRecorder(geom) {
        const dir = home + "/Videos/Recordings"
        recordFile = dir + "/" + stamp() + ".mp4"
        recorder.command = ["sh", "-c",
            'mkdir -p "$1"; a=""; [ "$3" = sound ] && a="--audio=$(pactl get-default-sink).monitor"; ' +
            'if [ -n "$4" ]; then t="-g"; v="$4"; else t="-o"; v=$(hyprctl monitors -j | jq -r \'.[] | select(.focused) | .name\'); fi; ' +
            'notify-send -a Recorder "Recording started" "Press the key again to stop"; exec wf-recorder $a $t "$v" -f "$2"',
            "_", dir, recordFile, pendingSound ? "sound" : "", geom]
        recordTarget = geom === "" ? "the screen · " + (Hyprland.focusedMonitor?.name ?? "") : "an area"
        recordSound = pendingSound
        const m = geom.match(/^(-?\d+),(-?\d+) (\d+)x(\d+)$/)
        recordRegion = m ? { x: Number(m[1]), y: Number(m[2]), w: Number(m[3]), h: Number(m[4]) } : null
        recordStart = Date.now()
        now = recordStart
        recorder.running = true
    }
    // Stops a running recording (SIGINT finalises the mp4) or cancels a pending region pick.
    function stopRecording() {
        if (selecting) selector.signal(15)
        else if (recording) recorder.signal(2)
    }
    function toggleRecording(mode, sound) { (recording || selecting) ? stopRecording() : startRecording(mode, sound === true) }

    Timer { interval: 1000; repeat: true; running: root.recording; onTriggered: root.now = Date.now() }

    // Region picker for recordings and screenshots. Kept apart from the recorder so the red dot only shows once recording starts.
    Process {
        id: selector
        // stdin must be closed: slurp reads predefined boxes from a non-terminal stdin and would wait
        // forever on the pipe Quickshell keeps open.
        command: ["sh", "-c", "exec slurp </dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const g = text.trim()
                root.selecting = false
                if (g === "") return
                if (root.pickFor === "shot") root.saveShot('set -- -g "' + g + '"')
                else root.launchRecorder(g)
            }
        }
        onExited: root.selecting = false
    }

    Process {
        id: recorder
        onExited: (code) => {
            root.recordRegion = null
            if (code === 0 || code === 130)
                Quickshell.execDetached(["notify-send", "-a", "Recorder", "Recording saved", root.recordFile])
            else
                Quickshell.execDetached(["notify-send", "-a", "Recorder", "-u", "critical", "Recording failed", "wf-recorder exited with " + code])
        }
    }
}
