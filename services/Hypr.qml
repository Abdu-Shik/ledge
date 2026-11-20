pragma Singleton
import Quickshell
import QtQuick

// Hyprland 0.57 uses Lua; the old "dispatch workspace N" syntax is rejected,
// so actions go through `hyprctl eval`.
Singleton {
    function focusWorkspace(id) {
        Quickshell.execDetached(["hyprctl", "eval", `hl.dispatch(hl.dsp.focus({ workspace = "${id}" }))`])
    }

    function toggleScratchpad() {
        Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(hl.dsp.workspace.toggle_special('scratch'))"])
    }
}
