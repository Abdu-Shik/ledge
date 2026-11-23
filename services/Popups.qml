pragma Singleton
import Quickshell
import Quickshell.Hyprland
import QtQuick
import qs.config

// Shared popup state. `pinned` forces a popup open (IPC / keybind); empty = none.
Singleton {
    property string pinned: ""
    // Screen the pinned popup belongs to: the focused monitor when it was pinned. Bar notches
    // open only there, not on every screen.
    property string pinnedScreen: ""
    onPinnedChanged: pinnedScreen = pinned ? (Hyprland.focusedMonitor?.name ?? "") : ""
    // Height of the right-corner notch; toasts stack below it instead of covering its popup.
    property real rightExtent: 0
    // Number of notification drawers currently open; toasts hide while this is above zero.
    property int notifDrawers: 0
    // Sub-page expanded in a popup: "wifi" / "bluetooth" / "apps" / "power" (status); "" = none.
    property string detail: ""

    // Active tab of the island popup: "overview" / "performance" / "wallpapers".
    property string islandTab: "overview"
    // Tabs hidden in Settings › Island fall back to the overview.
    function islandTabShown(name) {
        return name === "performance" ? Prefs.island.performanceTab
            : name === "wallpapers" ? Prefs.island.wallpapersTab : true
    }
    Connections {
        target: Prefs.island
        function onPerformanceTabChanged() { if (!Popups.islandTabShown(Popups.islandTab)) Popups.setIslandTab("overview") }
        function onWallpapersTabChanged() { if (!Popups.islandTabShown(Popups.islandTab)) Popups.setIslandTab("overview") }
    }
    // Wallpapers tab pins the island open (hover would drop it while browsing); other tabs unpin it.
    function setIslandTab(name) {
        if (!islandTabShown(name)) name = "overview"
        islandTab = name
        if (name === "wallpapers") pinned = "island"
        else if (pinned === "island") pinned = ""
    }

    // Launcher search text set from outside (qs ipc call popups query <text>).
    property string query: ""

    // Section shown in the Settings window: appearance / island / bar / launcher / notifications /
    // network / bluetooth / capture / displays / lock / power / shortcuts / about. Kept here so every screen's window opens on the same one.
    property string settingsPage: "appearance"
    // Open Settings on `page` ("" = the last one); closes it if it already shows that page.
    function toggleSettings(page) {
        if (pinned === "settings" && (!page || page === settingsPage)) { close(); return }
        if (page) settingsPage = page
        pinned = "settings"
    }

    function toggle(name) { pinned = (pinned === name) ? "" : name }
    function close() { pinned = ""; detail = ""; if (islandTab === "wallpapers") islandTab = "overview" }
}
