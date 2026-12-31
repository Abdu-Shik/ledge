pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs.config

// Night light = a long-running hyprsunset; stopping the process restores colours.
// Warmth and the schedule are in Settings › Appearance. With a schedule, night light switches at
// the start and end times; switching it by hand holds until the next of the two.
// The state is saved to ~/.config/ledge/nightlight.json so a reload or a new session keeps it.
Singleton {
    id: root
    property bool on: false
    property real changedAt: 0      // when `on` was last set, ms since epoch
    readonly property int temperature: Prefs.nightLight.temperature
    readonly property bool scheduled: Prefs.nightLight.schedule
    readonly property int from: Prefs.nightLight.from
    readonly property int to: Prefs.nightLight.to
    readonly property string stateDir: Quickshell.env("HOME") + "/.config/ledge"

    function toggle(): void { set(!on) }

    function set(v): void {
        on = v
        changedAt = Date.now()
        Quickshell.execDetached(["mkdir", "-p", stateDir])
        stateFile.setText(JSON.stringify({ on, at: changedAt }) + "\n")
    }

    // Minutes after midnight -> "20:00"
    function clock(min) { return String(Math.floor(min / 60)).padStart(2, "0") + ":" + String(min % 60).padStart(2, "0") }

    // Latest time the clock showed `min` minutes after midnight, ms since epoch.
    function lastTime(min) {
        const d = new Date()
        d.setHours(Math.floor(min / 60), min % 60, 0, 0)
        if (d.getTime() > Date.now()) d.setDate(d.getDate() - 1)
        return d.getTime()
    }
    // Apply the schedule if a start or end has passed since the last change. Comparing times, not
    // waiting for the moment, also covers one that passed during sleep or while logged out.
    function check(): void {
        if (!Prefs.loaded || !scheduled || from === to) return
        const start = lastTime(from), end = lastTime(to)
        if (changedAt < Math.max(start, end)) set(start > end)
    }
    // Schedule switched on or its times edited: follow it from now, whatever was set by hand.
    function restart(): void { if (Prefs.loaded && ready) { changedAt = 0; check() } }
    property bool ready: false
    onScheduledChanged: restart()
    onFromChanged: restart()
    onToChanged: restart()
    Timer { interval: 20000; repeat: true; triggeredOnStart: true; running: root.scheduled && root.ready; onTriggered: root.check() }

    FileView {
        id: stateFile
        printErrors: false
        path: root.stateDir + "/nightlight.json"
        blockLoading: true
        watchChanges: false
    }

    Component.onCompleted: {
        try {
            const s = JSON.parse(stateFile.text())
            on = s.on === true
            changedAt = s.at ?? 0
        } catch (e) {}
        if (Prefs.loaded) settle.start()
    }
    // Settings arrive just after startup: that is not the user editing them.
    Connections { target: Prefs; function onLoadedChanged() { settle.start() } }
    Timer { id: settle; interval: 0; onTriggered: root.ready = true }

    Process {
        running: root.on && Prefs.loaded
        command: ["hyprsunset", "-t", String(root.temperature)]
    }
    // A running hyprsunset takes a new temperature without a restart, so the slider does not flicker.
    onTemperatureChanged: if (on && ready) apply.restart()
    Timer {
        id: apply
        interval: 60
        onTriggered: Quickshell.execDetached(["hyprctl", "hyprsunset", "temperature", String(root.temperature)])
    }
}
