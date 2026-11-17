pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Backlight via brightnessctl. `available` is false when there is no backlight device.
Singleton {
    id: root

    property real level: 0        // 0..1
    property bool available: false
    property real pending: -1     // latest requested level while a set is still running

    function refresh() { reader.running = true }

    // Drag-friendly: only one brightnessctl runs at a time, the newest request wins.
    function set(frac) {
        const f = Math.max(0.01, Math.min(1, frac))   // never go fully dark
        level = f
        if (setter.running) { pending = f; return }
        setter.command = ["brightnessctl", "-q", "set", Math.round(f * 100) + "%"]
        setter.running = true
    }

    Component.onCompleted: refresh()

    Process {
        id: reader
        command: ["brightnessctl", "-m"]
        stdout: StdioCollector {
            onStreamFinished: {
                // name,class,current,percent,max
                const pct = parseInt(text.split(",")[3])
                root.available = !isNaN(pct)
                if (root.available) root.level = pct / 100
            }
        }
    }

    Process {
        id: setter
        onRunningChanged: {
            if (running || root.pending < 0) return
            const f = root.pending
            root.pending = -1
            root.set(f)
        }
    }
}
