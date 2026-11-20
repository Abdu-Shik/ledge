pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Brightness per output, keyed by connector name ("eDP-1", "HDMI-A-1").
// The built-in panel goes through brightnessctl (backlight); external screens through
// ddcutil (DDC/CI, VCP 0x10). Outputs that support neither are left out.
Singleton {
    id: root

    // name -> { kind: "backlight" | "ddc", bus: int, max: int }
    property var outputs: ({})
    // name -> 0..1
    property var levels: ({})
    // Built-in panel that owns the backlight, "" when there is none.
    property string backlightOutput: ""

    readonly property bool hasBacklight: backlightOutput !== ""
    readonly property bool available: Object.keys(outputs).length > 0

    function has(name) { return outputs[name] !== undefined }
    function levelOf(name) { return levels[name] ?? 0 }
    function kindOf(name) { return outputs[name]?.kind ?? "" }

    function refresh() {
        if (!backlightReader.running) backlightReader.running = true
        if (!detector.running) detector.running = true
    }

    // Drag-friendly: one command per kind at a time, the newest request per output wins.
    property var pending: ({})   // name -> latest requested level while a set is running
    function set(name, frac) {
        const o = outputs[name]
        if (!o) return
        const f = Math.max(0.01, Math.min(1, frac))   // never go fully dark
        storeLevel(name, f)
        const p = Object.assign({}, pending)
        p[name] = f
        pending = p
        pump()
    }

    function storeLevel(name, f) {
        const l = Object.assign({}, levels)
        l[name] = f
        levels = l
    }

    function pump() {
        for (const name of Object.keys(pending)) {
            const o = outputs[name]
            const f = pending[name]
            if (!o) { dropPending(name); continue }
            if (o.kind === "backlight" && !backlightSetter.running) {
                dropPending(name)
                backlightSetter.command = ["brightnessctl", "-q", "set", Math.round(f * 100) + "%"]
                backlightSetter.running = true
            } else if (o.kind === "ddc" && !ddcSetter.running) {
                dropPending(name)
                ddcSetter.command = ["ddcutil", "--bus", String(o.bus), "--noverify", "setvcp", "10", String(Math.round(f * o.max))]
                ddcSetter.running = true
            }
        }
    }
    function dropPending(name) {
        const p = Object.assign({}, pending)
        delete p[name]
        pending = p
    }

    function setOutput(name, info) {
        const o = Object.assign({}, outputs)
        if (info) o[name] = info
        else delete o[name]
        outputs = o
    }

    Component.onCompleted: refresh()

    // Screens come and go (hotplug): look again.
    Connections {
        target: Quickshell
        function onScreensChanged() { rescan.restart() }
    }
    Timer { id: rescan; interval: 1500; onTriggered: root.refresh() }

    // --- Backlight (built-in panel) -----------------------------------------------------
    Process {
        id: backlightReader
        command: ["brightnessctl", "-m"]
        stdout: StdioCollector {
            onStreamFinished: {
                // name,class,current,percent,max
                const pct = parseInt(text.split(",")[3])
                const panel = Quickshell.screens.map(s => s.name).find(n => /^(eDP|LVDS|DSI)-/.test(n)) ?? ""
                if (root.backlightOutput !== "" && root.backlightOutput !== panel) root.setOutput(root.backlightOutput, null)
                if (isNaN(pct) || panel === "") { root.backlightOutput = ""; return }
                root.backlightOutput = panel
                root.setOutput(panel, { kind: "backlight", bus: -1, max: 100 })
                root.storeLevel(panel, pct / 100)
            }
        }
    }
    Process {
        id: backlightSetter
        onRunningChanged: if (!running) root.pump()
    }

    // --- DDC/CI (external screens) ------------------------------------------------------
    // `ddcutil detect --brief` lists one block per display: "I2C bus: /dev/i2c-3" and
    // "DRM connector: card1-HDMI-A-1". Invalid ones (the built-in panel) are skipped.
    Process {
        id: detector
        command: ["ddcutil", "detect", "--brief"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = {}
                for (const block of text.split(/\n\s*\n/)) {
                    if (!/^Display \d+/m.test(block)) continue
                    const bus = block.match(/I2C bus:\s*\/dev\/i2c-(\d+)/)
                    const conn = block.match(/DRM connector:\s*card\d+-(\S+)/)
                    if (bus && conn) found[conn[1]] = parseInt(bus[1])
                }
                // Forget DDC outputs that are gone; read the level of the rest.
                for (const name of Object.keys(root.outputs))
                    if (root.outputs[name].kind === "ddc" && found[name] === undefined) root.setOutput(name, null)
                const pairs = Object.keys(found).map(n => n + " " + found[n])
                if (pairs.length === 0) return
                ddcReader.command = ["sh", "-c",
                    'for p in "$@"; do n=${p% *}; b=${p#* }; ' +
                    'printf "%s %s " "$n" "$b"; ddcutil --bus "$b" getvcp 10 --brief 2>/dev/null || echo; done',
                    "_"].concat(pairs)
                ddcReader.running = true
            }
        }
    }
    Process {
        id: ddcReader
        stdout: StdioCollector {
            onStreamFinished: {
                // "<name> <bus> VCP 10 C <current> <max>"
                for (const line of text.split("\n")) {
                    const m = line.match(/^(\S+) (\d+) VCP 10 C (\d+) (\d+)/)
                    if (!m) {
                        const bad = line.match(/^(\S+) \d+/)
                        if (bad && root.kindOf(bad[1]) === "ddc") root.setOutput(bad[1], null)
                        continue
                    }
                    const max = Math.max(1, parseInt(m[4]))
                    root.setOutput(m[1], { kind: "ddc", bus: parseInt(m[2]), max: max })
                    root.storeLevel(m[1], parseInt(m[3]) / max)
                }
            }
        }
    }
    Process {
        id: ddcSetter
        onRunningChanged: if (!running) root.pump()
    }
}
