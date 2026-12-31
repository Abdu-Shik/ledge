pragma Singleton
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import qs.config

// Shared popup state. `pinned` forces a popup open (IPC / keybind); empty = none.
Singleton {
    property string pinned: ""
    // Screen the pinned popup belongs to: the monitor under the cursor when it was pinned. Bar
    // notches and the launcher open only there, not on every screen. While hyprctl answers it holds
    // `pendingScreen`, which matches no screen, so nothing flashes on the wrong one.
    property string pinnedScreen: ""
    readonly property string pendingScreen: "\u0000pending"
    onPinnedChanged: {
        if (!pinned) { pinnedScreen = ""; return }
        pinnedScreen = pendingScreen
        if (!cursorProc.running) cursorProc.running = true
    }
    // Monitor under the cursor; the focused monitor when the query fails.
    Process {
        id: cursorProc
        command: ["hyprctl", "-j", "cursorpos"]
        stdout: StdioCollector {
            onStreamFinished: {
                // Someone already chose a screen (a notch pinned from its own screen).
                if (Popups.pinnedScreen !== Popups.pendingScreen) return
                let name = ""
                try {
                    const c = JSON.parse(text)
                    const s = Quickshell.screens.find(s => c.x >= s.x && c.x < s.x + s.width
                        && c.y >= s.y && c.y < s.y + s.height)
                    name = s?.name ?? ""
                } catch (e) {}
                Popups.pinnedScreen = name || (Hyprland.focusedMonitor?.name ?? "")
            }
        }
        onExited: code => {
            if (code !== 0 && Popups.pinnedScreen === Popups.pendingScreen)
                Popups.pinnedScreen = Hyprland.focusedMonitor?.name ?? ""
        }
    }
    // Height of the right-corner notch; toasts stack below it instead of covering its popup.
    property real rightExtent: 0
    // Number of notification drawers currently open; toasts hide while this is above zero.
    property int notifDrawers: 0
    // Sub-page expanded in a popup: "wifi" / "bluetooth" / "sound" / "power" (status); "" = none.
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
    // Nested page inside the current section ("cursor" in Appearance); "" = the section itself.
    property string settingsSub: ""
    onSettingsPageChanged: settingsSub = ""
    // Open Settings on `page` ("" = the last one); closes it if it already shows that page.
    function toggleSettings(page) {
        // Nested pages: "cursor" = Appearance › Cursor.
        const sub = page === "cursor" ? "cursor" : ""
        if (sub) page = "appearance"
        if (pinned === "settings" && (!page || page === settingsPage) && sub === settingsSub) { close(); return }
        if (page) settingsPage = page
        settingsSub = sub
        pinned = "settings"
    }

    function toggle(name) { pinned = (pinned === name) ? "" : name }
    function close() { pinned = ""; detail = ""; if (islandTab === "wallpapers") islandTab = "overview" }
}
