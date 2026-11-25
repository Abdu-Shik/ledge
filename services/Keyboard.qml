pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

// Keyboard state: active layout (from Hyprland) and Caps Lock (from the LED in sysfs; Hyprland has
// no event for it, so one small shell loop prints the LED state a few times a second).
Singleton {
    id: root

    property var layouts: []          // ["us", "ru"]
    property int index: 0
    readonly property bool multi: layouts.length > 1
    readonly property string code: (layouts[index] ?? "").toUpperCase()

    property bool caps: false
    property bool led: false
    // Dev only: qs ipc call keyboard caps true|false
    function simulateCaps(on) { caps = on; Osd.showCaps(on) }

    // A layout switch on every keyboard fires a burst of activelayout events; one arriving while
    // hyprctl runs would be dropped (running = true is a no-op then), so it queues one more run.
    property bool again: false
    function refresh() { if (devices.running) again = true; else devices.running = true }

    Process {
        id: devices
        command: ["hyprctl", "devices", "-j"]
        onExited: if (root.again) { root.again = false; running = true }
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const kb = JSON.parse(text).keyboards.find(k => k.main)
                    if (!kb) return
                    root.layouts = kb.layout.split(",").map(s => s.trim()).filter(s => s !== "")
                    root.index = kb.active_layout_index
                } catch (e) {}
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) { if (event.name === "activelayout") root.refresh() }
    }
    Component.onCompleted: refresh()

    // Prints "1" while any keyboard's Caps Lock LED is lit, "0" otherwise.
    property bool armed: false
    Timer { running: true; interval: 1500; onTriggered: root.armed = true }
    Process {
        running: true
        command: ["sh", "-c", "while :; do cat /sys/class/leds/*::capslock/brightness 2>/dev/null | grep -q 1 && echo 1 || echo 0; sleep 0.3; done"]
        stdout: SplitParser {
            onRead: line => {
                const on = line.trim() === "1"
                if (on === root.led) return      // only react to real LED changes
                root.led = on
                root.caps = on
                if (root.armed) Osd.showCaps(on)
            }
        }
    }
}
