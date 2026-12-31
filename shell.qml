//@ pragma UseQApplication
import Quickshell
import Quickshell.Io
import QtQuick
import qs.modules.bar
import qs.modules.battery
import qs.modules.capture
import qs.modules.lock
import qs.modules.notifications
import qs.modules.overview
import qs.modules.polkit
import qs.modules.share
import qs.modules.shortcuts
import qs.modules.wallpaper
import qs.config
import qs.services

ShellRoot {
    // Start reading settings.json now, before anything that uses Prefs is shown.
    Component.onCompleted: void Prefs.loaded

    // One set of notches per screen; screens appear/disappear on hotplug.
    Variants {
        model: Quickshell.screens

        Bar {
            required property var modelData
            screen: modelData
        }
    }

    Variants {
        model: Quickshell.screens

        Wallpaper {
            required property var modelData
            screen: modelData
        }
    }

    // Dashed outline around a region recording.
    Variants {
        model: Quickshell.screens

        RecordingOutline {
            required property var modelData
            screen: modelData
        }
    }

    // Session lock (all screens, PAM).
    Lock { id: sessionLock }

    SharePicker {}

    // Polkit agent: admin password prompts in the lock screen's style.
    PolkitPrompt {}

    Overview { id: overview }

    Shortcuts { overview: overview }

    // qs ipc call overview next|prev|confirm  (Alt+Tab style switcher; also: popups toggle overview)
    IpcHandler {
        target: "overview"
        function next(): void { overview.open(1) }
        function prev(): void { overview.open(-1) }
        function confirm(): void { overview.confirm() }
    }

    LowBattery { id: lowBattery }

    // Dev only: qs ipc call battery simulate <percent>  (-1 = real battery)
    IpcHandler {
        target: "battery"
        function simulate(percent: int): void { if (Session.dev) lowBattery.simulated = percent }
    }

    // Single notification stack (not per screen).
    Toasts {}

    // qs ipc call notifs dnd true|false / qs ipc call notifs clear
    IpcHandler {
        target: "notifs"
        function dnd(on: bool): void { Notifs.dnd = on }
        function clear(): void { Notifs.clearAll() }
    }

    // qs ipc call session lock|suspend|reboot|shutdown (only logged in dev mode)
    IpcHandler {
        target: "session"
        function lock(): void { Session.lock() }
        // Nested session only: unlock without a password.
        function unlockDev(): void { sessionLock.devUnlock() }
        function suspend(): void { Session.suspend() }
        function reboot(): void { Session.reboot() }
        function shutdown(): void { Session.shutdown() }
    }

    // Load the idle chain at startup (singletons are created on first use).
    Connections { target: Idle }
    // Connection-drop toasts and Bluetooth reconnect / audio switching run without any UI open.
    Connections { target: Net }
    Connections { target: Bt }

    // qs ipc call idle keepAwake true|false / toggle
    IpcHandler {
        target: "idle"
        function keepAwake(on: bool): void { Idle.keepAwake = on }
        function toggle(): void { Idle.toggle() }
    }

    // qs ipc call popups toggle <workspaces|island|status>
    IpcHandler {
        target: "popups"
        function toggle(name: string): void { Popups.toggle(name) }
        function close(): void { Popups.close() }
        // qs ipc call popups settings <appearance|cursor|island|bar|launcher|notifications|network|bluetooth|capture|displays|lock|power|shortcuts|about>
        function settings(page: string): void { Popups.toggleSettings(page) }
        // Power page of the status popup (qs ipc call popups power)
        function power(): void { Popups.detail = "power" }
        function tab(name: string): void { Popups.setIslandTab(name); Popups.pinned = "island" }
        // qs ipc call popups query <text>: open the launcher with that search
        function query(text: string): void { Popups.pinned = "launcher"; Popups.query = text }
        // qs ipc call popups tab <overview|performance|wallpapers>: open the island on that tab
    // (also: qs ipc call wallpaper set <path>)
    // qs ipc call popups detail <wifi|bluetooth|sound|power|none>: expand a sub-page in a popup
        function detail(name: string): void { Popups.detail = name === "none" ? "" : name }
    }

    // Dev mode only: qs ipc call share simulate <app> <target> | clear
    IpcHandler {
        target: "share"
        function simulate(app: string, target: string): void { if (Session.dev) Share.simulated = { app, target } }
        function clear(): void { Share.simulated = null }
        // Used by dist/ledge-share-picker; confirm/cancel also work from a keybind.
        function pick(dir: string): void { Share.pickerDir = dir }
        function confirm(): void { Share.confirmRequested() }
        function cancel(): void { Share.cancelRequested() }
    }

    // qs ipc call displays mode <extend|mirror|external|builtin> | source <output> | apply | keep | revert | dump
    IpcHandler {
        target: "displays"
        function mode(m: string): void { Displays.setMode(m) }
        // Screen the others copy in mirror mode
        function source(output: string): void { Displays.setMirrorSource(output) }
        function apply(): void { Displays.apply() }
        function keep(): void { Displays.keep() }
        function revert(): void { Displays.revert() }
        function dump(): string { return JSON.stringify(Displays.draft.map(c => ({ n: c.name, w: c.w, h: c.h, x: c.x, y: c.y, off: c.disabled, mir: c.mirror, s: c.scale }))) }
    }

    // qs ipc call capture screenshot region|window|screen | pick | record region|screen | stop
    IpcHandler {
        target: "capture"
        function screenshot(mode: string): void { Capture.screenshot(mode) }
        function pick(): void { Capture.pickColor() }
        function record(mode: string): void { Capture.toggleRecording(mode) }
        // qs ipc call capture area "x,y wxh": record that area (global coordinates), no picker
        function area(geom: string): void { Capture.recordArea(geom) }
        function stop(): void { Capture.stopRecording() }
    }

    // Dev only: qs ipc call keyboard caps true|false
    IpcHandler {
        target: "keyboard"
        function caps(on: bool): void { if (Session.dev) Keyboard.simulateCaps(on) }
    }

    // qs ipc call wallpaper set <absolute path>
    IpcHandler {
        target: "wallpaper"
        function set(path: string): void { Wallpapers.set(path) }
        function get(): string { return Wallpapers.current }
    }

    // qs ipc call osd volume|brightness  (call after changing it from a keybind)
    IpcHandler {
        target: "osd"
        function volume(): void { Osd.showVolume() }
        function brightness(): void { Osd.showBrightness() }
    }

    // qs ipc call brightness list / set <output> <percent>  (e.g. set HDMI-A-1 60)
    IpcHandler {
        target: "brightness"
        function list(): string {
            return Object.keys(Brightness.outputs).map(n =>
                n + " " + Brightness.outputs[n].kind + " " + Math.round(Brightness.levelOf(n) * 100) + "%").join("\n")
        }
        function set(output: string, percent: int): void { Brightness.set(output, percent / 100) }
    }
}
