import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import QtQuick
import qs.services

// Global shortcuts, registered with Hyprland as "ledge:<name>" (bind them with
// hl.dsp.global("ledge:launcher") etc.; dist/keybinds.lua has a ready-made set). They work
// while locked only if the bind has the `locked` flag, and never touch the lock screen itself.
Scope {
    id: root

    // The Overview window (declared in shell.qml).
    property var overview: null

    component Shortcut: GlobalShortcut {
        appid: "ledge"
    }

    // Popups and drawers
    Shortcut { name: "launcher"; description: "Toggle the launcher drawer"; onPressed: Popups.toggle("launcher") }
    Shortcut { name: "notifications"; description: "Toggle the notification drawer"; onPressed: Popups.toggle("notifs") }
    Shortcut { name: "dock"; description: "Toggle the dock"; onPressed: Popups.toggle("dock") }
    Shortcut { name: "status"; description: "Toggle quick settings"; onPressed: Popups.toggle("status") }
    Shortcut { name: "island"; description: "Toggle the clock island"; onPressed: Popups.toggle("island") }
    Shortcut { name: "workspaces"; description: "Toggle the workspaces popup"; onPressed: Popups.toggle("workspaces") }
    Shortcut { name: "settings"; description: "Toggle the settings window"; onPressed: Popups.toggleSettings("") }
    Shortcut { name: "displays"; description: "Toggle display settings"; onPressed: Popups.toggleSettings("displays") }
    Shortcut { name: "closeAll"; description: "Close any open popup"; onPressed: Popups.close() }

    // Window switcher
    Shortcut { name: "overviewNext"; description: "Switch to the next window"; onPressed: root.overview?.open(1) }
    Shortcut { name: "overviewPrev"; description: "Switch to the previous window"; onPressed: root.overview?.open(-1) }

    // Session
    Shortcut { name: "lock"; description: "Lock the session"; onPressed: Session.lock() }
    Shortcut { name: "clearNotifs"; description: "Dismiss all notifications"; onPressed: Notifs.clearAll() }
    Shortcut { name: "dnd"; description: "Toggle do not disturb"; onPressed: Notifs.dnd = !Notifs.dnd }

    // Capture
    Shortcut { name: "screenshot"; description: "Screenshot a region"; onPressed: Capture.screenshot("region") }
    Shortcut { name: "screenshotScreen"; description: "Screenshot the screen"; onPressed: Capture.screenshot("screen") }
    Shortcut { name: "screenshotWindow"; description: "Screenshot the active window"; onPressed: Capture.screenshot("window") }
    Shortcut { name: "record"; description: "Start or stop screen recording"; onPressed: Capture.toggleRecording("screen") }
    Shortcut { name: "recordSound"; description: "Start or stop screen recording with system sound"; onPressed: Capture.toggleRecording("screen", true) }
    Shortcut { name: "recordRegion"; description: "Start or stop recording a region"; onPressed: Capture.toggleRecording("region") }
    Shortcut { name: "colorPicker"; description: "Pick a color"; onPressed: Capture.pickColor() }

    // Brightness (5 % steps, with the OSD)
    Shortcut { name: "brightnessUp"; description: "Brightness up"; onPressed: root.nudgeBrightness(0.05) }
    Shortcut { name: "brightnessDown"; description: "Brightness down"; onPressed: root.nudgeBrightness(-0.05) }
    // Acts on the focused screen; falls back to the built-in panel when that screen has no control.
    function nudgeBrightness(d) {
        let name = Hyprland.focusedMonitor?.name ?? ""
        if (!Brightness.has(name)) name = Brightness.backlightOutput
        if (!Brightness.has(name)) return
        Brightness.set(name, Brightness.levelOf(name) + d)
        Osd.showBrightnessLevel(Brightness.levelOf(name))
    }

    // Media keys act on the player that is playing, else the one that played last, else the first.
    readonly property var playing: Mpris.players.values.find(p => p.isPlaying) ?? null
    property var lastPlayed: null
    onPlayingChanged: if (playing) lastPlayed = playing
    readonly property var player: playing
        ?? Mpris.players.values.find(p => p === lastPlayed)
        ?? Mpris.players.values[0] ?? null
    Shortcut { name: "mediaToggle"; description: "Play or pause"; onPressed: root.player?.togglePlaying() }
    Shortcut { name: "mediaNext"; description: "Next track"; onPressed: root.player?.next() }
    Shortcut { name: "mediaPrev"; description: "Previous track"; onPressed: root.player?.previous() }
    Shortcut { name: "mediaStop"; description: "Stop playback"; onPressed: root.player?.stop() }
}
