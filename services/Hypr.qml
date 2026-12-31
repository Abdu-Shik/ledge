pragma Singleton
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick

// Hyprland 0.57 uses Lua; the old "dispatch workspace N" syntax is rejected,
// so actions go through `hyprctl eval`.
Singleton {
    id: root

    function focusWorkspace(id) {
        Quickshell.execDetached(["hyprctl", "eval", `hl.dispatch(hl.dsp.focus({ workspace = "${id}" }))`])
    }

    function toggleScratchpad() {
        Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(hl.dsp.workspace.toggle_special('scratch'))"])
    }

    // Command that turns every screen on or off.
    function dpmsCommand(on) {
        return ["hyprctl", "eval", `hl.dispatch(hl.dsp.dpms({ action = "${on ? "on" : "off"}" }))`]
    }

    // Open special workspace per monitor: { "eDP-1": "special:special" }. A special workspace is an
    // overlay on one monitor only; a monitor without one is left out.
    property var special: ({})
    function specialOn(monitor) { return (special[monitor] ?? "") !== "" }

    function setSpecial(monitor, name) {
        const next = Object.assign({}, special)
        if (name) next[monitor] = name
        else delete next[monitor]
        special = next
    }

    Connections {
        target: Hyprland
        // activespecial>>NAME,MONITOR; NAME is empty when the monitor's special closes.
        function onRawEvent(event) {
            if (event.name !== "activespecial") return
            const i = event.data.lastIndexOf(",")
            root.setSpecial(event.data.slice(i + 1), event.data.slice(0, i))
        }
    }

    // Starting state: one already open before the shell started.
    Process {
        running: true
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const next = {}
                    for (const m of JSON.parse(text))
                        if (m.specialWorkspace?.name) next[m.name] = m.specialWorkspace.name
                    root.special = next
                } catch (e) {}
            }
        }
    }
}
