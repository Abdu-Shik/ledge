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

    // Active tab of the island popup: "overview" / "performance" / "wallpapers".
    property string islandTab: "overview"
    // Wallpapers tab pins the island open (hover would drop it while browsing); other tabs unpin it.
    function setIslandTab(name) {
        islandTab = name
        if (name === "wallpapers") pinned = "island"
        else if (pinned === "island") pinned = ""
    }

    // Launcher search text set from outside (qs ipc call popups query <text>).
    property string query: ""

    function toggle(name) { pinned = (pinned === name) ? "" : name }
    function close() { pinned = ""; detail = ""; if (islandTab === "wallpapers") islandTab = "overview" }
}
