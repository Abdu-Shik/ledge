pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.UPower
import Quickshell.Services.Mpris
import QtQuick
import qs.config

// Idle chain: dim → lock → screen off → suspend, with shorter times on battery.
// Paused by "Keep awake", screen sharing, recording and a fullscreen window; apps that hold a
// Wayland idle inhibitor (a browser playing video) pause it too. Playing media only blocks suspend.
// Also locks before any sleep (lid, menu, systemctl) and holds the sleep until the lock is up.
Singleton {
    id: root

    property bool keepAwake: false
    function toggle(): void { keepAwake = !keepAwake }

    readonly property bool onBattery: UPower.onBattery
    // Seconds of no input before each step ("Auto" in Settings › Power and session).
    readonly property var autoAc: ({ dim: 300, lock: 330, off: 600, suspend: 1800 })
    readonly property var autoBattery: ({ dim: 120, lock: 180, off: 210, suspend: 600 })
    // Setting (-1 = auto, 0 = never, else minutes) to seconds; 0 = never.
    function pick(minutes, auto) { return minutes < 0 ? auto : minutes * 60 }
    readonly property var times: onBattery ? {
        dim: pick(Prefs.power.batDim, autoBattery.dim), lock: autoBattery.lock,
        off: pick(Prefs.power.batOff, autoBattery.off), suspend: pick(Prefs.power.batSuspend, autoBattery.suspend)
    } : {
        dim: pick(Prefs.power.acDim, autoAc.dim), lock: autoAc.lock,
        off: pick(Prefs.power.acOff, autoAc.off), suspend: pick(Prefs.power.acSuspend, autoAc.suspend)
    }
    // "Never" switches the monitor off. Its timeout still must not become 0, which would mean "idle
    // at once" if it were read before `enabled` changes.
    function timeout(s) { return s > 0 ? s : 3600 }

    // Why idling is paused, for the quick settings tile ("" = not paused).
    readonly property string pausedBy: keepAwake ? "keep awake"
        : Share.active ? "sharing"
        : Capture.recording ? "recording"
        : Fullscreen.active ? "fullscreen"
        : ""
    readonly property bool paused: pausedBy !== ""
    readonly property bool mediaPlaying: Mpris.players.values.some(p => p.isPlaying)

    // "10 min", "1 h", "30 s", "3 min 30 s"
    function span(s) {
        if (s === 0) return "never"
        if (s > 60 && s < 600 && s % 60) return Math.floor(s / 60) + " min " + (s % 60) + " s"
        return s >= 3600 && s % 3600 === 0 ? (s / 3600) + " h"
            : s >= 60 ? Math.round(s / 60) + " min" : s + " s"
    }

    // --- Dim -----------------------------------------------------------------------------
    // brightnessctl -s saves the level, -r restores it.
    property bool dimmed: false
    IdleMonitor {
        enabled: !root.paused && Brightness.hasBacklight && root.times.dim > 0
        timeout: root.timeout(root.times.dim)
        onIsIdleChanged: {
            if (isIdle && !root.dimmed) {
                root.dimmed = true
                // Save the level, then dim to 10 % unless it is already lower.
                Session.run("dim", ["sh", "-c",
                    'brightnessctl -q -s; c=$(brightnessctl -m | cut -d, -f4 | tr -d %); [ "$c" -gt 10 ] && brightnessctl -q set 10%'])
            } else if (!isIdle && root.dimmed) {
                root.dimmed = false
                Session.run("undim", ["brightnessctl", "-q", "-r"])
                refreshLater.restart()
            }
        }
    }

    Timer { id: refreshLater; interval: 300; onTriggered: Brightness.refresh() }

    // --- Lock ----------------------------------------------------------------------------
    // Settings › Power and session › Lock after idle: -1 = the chain above, 0 = never, else minutes.
    readonly property int lockAfter: Prefs.power.idleLock < 0 ? times.lock : Prefs.power.idleLock * 60
    IdleMonitor {
        enabled: !root.paused && Prefs.power.idleLock !== 0
        timeout: root.timeout(root.lockAfter)
        onIsIdleChanged: if (isIdle) Session.lock()
    }

    // --- Screen off ----------------------------------------------------------------------
    property bool screensOff: false
    IdleMonitor {
        enabled: !root.paused && root.times.off > 0
        timeout: root.timeout(root.times.off)
        onIsIdleChanged: {
            if (isIdle) { root.screensOff = true; Session.run("dpms off", Hypr.dpmsCommand(false)) }
            else if (root.screensOff) { root.screensOff = false; Session.run("dpms on", Hypr.dpmsCommand(true)) }
        }
    }

    // --- Suspend -------------------------------------------------------------------------
    IdleMonitor {
        enabled: !root.paused && !root.mediaPlaying && root.times.suspend > 0
        timeout: root.timeout(root.times.suspend)
        onIsIdleChanged: if (isIdle) Session.suspend()
    }

    // The system is about to sleep / has woken (logind PrepareForSleep). Bt reconnects on resume.
    signal sleeping()
    signal resumed()

    // --- Lock before sleep -------------------------------------------------------------------
    // Settings › Power and session › Lock before suspend turns this off.
    readonly property bool lockBeforeSleep: Prefs.power.lockBeforeSuspend
    onLockBeforeSleepChanged: lockBeforeSleep ? sleepDelay.take() : sleepDelay.release()
    // A logind "delay" inhibitor holds every sleep until we let go: on PrepareForSleep(true) lock,
    // give the lock surfaces a moment to draw, then release it. Retaken after resume.
    // It wraps `cat` on our stdin: closing stdin ends cat, systemd-inhibit exits with it and the
    // inhibitor is gone, with no stray child left behind (same when the shell exits).
    Process {
        id: sleepDelay
        running: !Session.dev && root.lockBeforeSleep
        stdinEnabled: true
        command: ["systemd-inhibit", "--what=sleep", "--mode=delay", "--who=ledge",
            "--why=Lock the screen before sleep", "cat"]
        function take() { if (Session.dev || !root.lockBeforeSleep || running) return; stdinEnabled = true; running = true }
        function release() { stdinEnabled = false }
    }
    Timer {
        id: releaseDelay
        interval: 600
        onTriggered: sleepDelay.release()
    }
    Process {
        running: !Session.dev
        command: ["dbus-monitor", "--system",
            "type='signal',interface='org.freedesktop.login1.Manager',member='PrepareForSleep'"]
        stdout: SplitParser {
            // The signal line is followed by its argument: "   boolean true" / "   boolean false".
            onRead: line => {
                const l = line.trim()
                if (l === "boolean true") {
                    root.sleeping()
                    if (root.lockBeforeSleep) Session.lock()
                    releaseDelay.restart()
                } else if (l === "boolean false") {
                    Quickshell.execDetached(Hypr.dpmsCommand(true))
                    root.screensOff = false
                    sleepDelay.take()
                    root.resumed()
                }
            }
        }
    }
}
