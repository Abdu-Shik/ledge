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
            screen: 'set --'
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

    // mode: "region" | "screen"
    property string recordFile: ""
    function startRecording(mode) {
        if (recording) return
        const dir = home + "/Videos/Recordings"
        recordFile = dir + "/" + stamp() + ".mp4"
        recorder.command = ["sh", "-c",
            'mkdir -p "$1"; if [ "$3" = region ]; then g=$(slurp) || exit 1; exec wf-recorder -g "$g" -f "$2"; else exec wf-recorder -f "$2"; fi',
            "_", dir, recordFile, mode]
        recorder.running = true
    }
    function stopRecording() { if (recording) recorder.signal(2) }   // SIGINT finalises the file
    function toggleRecording(mode) { recording ? stopRecording() : startRecording(mode) }

    Process {
        id: recorder
        onExited: (code) => {
            if (code === 0 || code === 130)
                Quickshell.execDetached(["notify-send", "-a", "Recorder", "Recording saved", root.recordFile])
        }
    }
}
