pragma Singleton
import Quickshell
import Quickshell.Io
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
        const dir = home + "/Pictures/Screenshots"
        const file = dir + "/" + stamp() + ".png"
        Quickshell.execDetached(["sh", "-c", 'd="$1"; f="$2"; mkdir -p "$d"; ' + geom + '; grim "$@" "$f" && wl-copy < "$f" && notify-send -a Screenshot -i "$f" "Screenshot saved" "$f"', "_", dir, file])
    }

    function pickColor() {
        Quickshell.execDetached(["sh", "-c",
            'c=$(hyprpicker -a -n) && [ -n "$c" ] && notify-send -a "Color picker" "Copied $c" "Color copied to the clipboard"'])
    }

    // mode: "region" | "screen" (the focused monitor; wf-recorder cannot pick one itself); sound: also record what the speakers play (default sink monitor).
    property string recordFile: ""
    function startRecording(mode, sound) {
        if (recording) return
        const dir = home + "/Videos/Recordings"
        recordFile = dir + "/" + stamp() + ".mp4"
        recorder.command = ["sh", "-c",
            'mkdir -p "$1"; a=""; [ "$4" = sound ] && a="--audio=$(pactl get-default-sink).monitor"; ' +
            'if [ "$3" = region ]; then g=$(slurp) || exit 1; notify-send -a Recorder "Recording started" "Press the key again to stop"; exec wf-recorder $a -g "$g" -f "$2"; ' +
            'else o=$(hyprctl monitors -j | jq -r \'.[] | select(.focused) | .name\'); notify-send -a Recorder "Recording started" "Press the key again to stop"; exec wf-recorder $a -o "$o" -f "$2"; fi',
            "_", dir, recordFile, mode, sound ? "sound" : ""]
        recorder.running = true
    }
    function stopRecording() { if (recording) recorder.signal(2) }   // SIGINT finalises the file
    function toggleRecording(mode, sound) { recording ? stopRecording() : startRecording(mode, sound === true) }

    Process {
        id: recorder
        onExited: (code) => {
            if (code === 0 || code === 130)
                Quickshell.execDetached(["notify-send", "-a", "Recorder", "Recording saved", root.recordFile])
            else if (code !== 1)   // 1 = region selection cancelled
                Quickshell.execDetached(["notify-send", "-a", "Recorder", "-u", "critical", "Recording failed", "wf-recorder exited with " + code])
        }
    }
}
