pragma Singleton
import Quickshell
import QtQuick

// Shared popup state. `pinned` forces a popup open (IPC / keybind); empty = none.
Singleton {
    property string pinned: ""
    // Height of the right-corner notch; toasts stack below it instead of covering its popup.
    property real rightExtent: 0
    // Number of notification drawers currently open; toasts hide while this is above zero.
    property int notifDrawers: 0
    // Sub-page expanded in a popup: "wifi" / "bluetooth" / "apps" (status) or "month" (island); "" = none.
    property string detail: ""

    // Launcher search text set from outside (qs ipc call popups query <text>).
    property string query: ""

    function toggle(name) { pinned = (pinned === name) ? "" : name }
    function close() { pinned = ""; detail = "" }
}
