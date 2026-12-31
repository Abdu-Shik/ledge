pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import qs.config

// Screenshots, screen recording and the colour picker, driven by `qs ipc call capture ...`
// (bind those to keys). Folders, cursor, sound and closing the island first come from
// Settings › Capture (defaults ~/Pictures/Screenshots and ~/Videos/Recordings).
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property bool recording: recorder.running

    function stamp() { return Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss") }
    // "~/x" -> "$HOME/x"
    function expand(p) { return p.startsWith("~") ? home + p.slice(1) : p }
    readonly property string shotDir: expand(Prefs.capture.screenshotDir)
    readonly property string recordDir: expand(Prefs.capture.recordingDir)

    // Close the island and other popups first, so they are not in the image and the area picker
    // gets the keyboard. Screen and window shots wait for the close animation.
    property string pendingGeom: ""
    Timer { id: afterClose; interval: 260; onTriggered: root.saveShot(root.pendingGeom) }

    // mode: "region" | "screen" | "window"; copies to the clipboard and notifies with a preview.
    function screenshot(mode) {
        const geom = {
            region: 'g=$(slurp -d) || exit 0; set -- -g "$g"',
            window: 'g=$(hyprctl activewindow -j | jq -r \'select(.address != null) | "\\(.at[0]),\\(.at[1]) \\(.size[0])x\\(.size[1])"\') ; [ -n "$g" ] || exit 0; set -- -g "$g"',
            screen: 'set -- -o "$(hyprctl monitors -j | jq -r \'.[] | select(.focused) | .name\')"'
        }[mode]
        if (geom === undefined) return
        const closing = Prefs.capture.closeIsland && Popups.pinned !== ""
        if (Prefs.capture.closeIsland) Popups.close()
        // Region: pick it with the shared selector so the notch shows "Drag to choose an area".
        if (mode === "region") {
            if (recording || selecting) return
            pickFor = "shot"; selecting = true; selector.running = true
            return
        }
        if (closing) { pendingGeom = geom; afterClose.restart() }
        else saveShot(geom)
    }
    // geom: shell snippet that sets the grim arguments ("set -- ...").
    function saveShot(geom) {
        const dir = shotDir
        const file = dir + "/" + stamp() + ".png"
        // $3 = "-c" to include the cursor (Settings › Capture).
        Quickshell.execDetached(["sh", "-c", 'd="$1"; f="$2"; c="$3"; mkdir -p "$d"; ' + geom + '; grim $c "$@" "$f" && wl-copy < "$f" && notify-send -a Screenshot -i "$f" "Screenshot saved" "$f"', "_", dir, file, Prefs.capture.includeCursor ? "-c" : ""])
    }

    // The image behind one of our screenshot notifications, "" for any other notification.
    function shotPath(n) { return n?.appName === "Screenshot" && n.body.startsWith("/") ? n.body : "" }

    // Annotate a screenshot in swappy. Closing it saves <name>_edited.png (then _edited-2, ...) next
    // to the original, which stays as it was, and copies the result to the clipboard.
    function edit(path) {
        Quickshell.execDetached(["sh", "-c",
            'f="$1"; fail() { notify-send -a "Screenshot editor" -u normal "Could not edit the screenshot" "$1"; exit 1; }\n'
            + 'command -v swappy >/dev/null || fail "swappy is not installed"\n'
            + '[ -f "$f" ] || fail "The file is gone: $f"\n'
            + 'b=$(printf %s "${f%.png}" | sed -E "s/_edited(-[0-9]+)?$//"); o="${b}_edited.png"; i=2\n'
            + 'while [ -e "$o" ]; do o="${b}_edited-$i.png"; i=$((i + 1)); done\n'
            + 'swappy -f "$f" -o "$o"; [ -s "$o" ] || fail "swappy did not save an image"\n'
            + 'wl-copy < "$o"; notify-send -a Screenshot -i "$o" "Edited screenshot saved" "$o"',
            "_", path])
    }

    function pickColor() {
        Quickshell.execDetached(["sh", "-c",
            'c=$(hyprpicker -a -n) && [ -n "$c" ] && notify-send -a "Color picker" "Copied $c" "Color copied to the clipboard"'])
    }

    // --- Recording -------------------------------------------------------------------------
    // mode: "region" | "screen" (the focused monitor; wf-recorder cannot pick one itself);
    // sound: true = record system sound (the recordSound keybind); otherwise Settings › Capture › Sound:
    // "system" (default sink monitor), "mic" (default source) or "none".
    property string recordFile: ""
    property bool selecting: false          // waiting for the region to be picked
    property string pickFor: "record"       // what the picked region is for: "record" | "shot"
    property string pendingSound: "none"
    property string recordTarget: ""        // for the recording card: "the screen · eDP-1" / "an area"
    property string recordSound: "none"       // "none" | "system" | "mic"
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
        pendingSound = sound === true ? "system" : Prefs.capture.recordingSound
        if (Prefs.capture.closeIsland) Popups.close()
        if (mode === "region") { pickFor = "record"; selecting = true; selector.running = true }
        else launchRecorder("")
    }
    // Record a known area ("x,y wxh", global logical pixels) without the picker.
    function recordArea(geom) {
        if (recording || selecting) return
        pendingSound = Prefs.capture.recordingSound
        launchRecorder(geom)
    }
    function launchRecorder(geom) {
        const dir = recordDir
        recordFile = dir + "/" + stamp() + ".mp4"
        recorder.command = ["sh", "-c",
            'mkdir -p "$1"; a=""; ' +
            'case "$3" in system) a="--audio=$(pactl get-default-sink).monitor";; mic) a="--audio=$(pactl get-default-source)";; esac; ' +
            'if [ -n "$4" ]; then t="-g"; v="$4"; else t="-o"; v=$(hyprctl monitors -j | jq -r \'.[] | select(.focused) | .name\'); fi; ' +
            'notify-send -a Recorder "Recording started" "Press the key again to stop"; exec wf-recorder $a $t "$v" -f "$2"',
            "_", dir, recordFile, pendingSound, geom]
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
