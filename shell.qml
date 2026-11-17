//@ pragma UseQApplication
import Quickshell
import Quickshell.Io
import QtQuick
import "bar"

ShellRoot {
    // One set of notches per screen; screens appear/disappear on hotplug.
    Variants {
        model: Quickshell.screens

        Bar {
            required property var modelData
            screen: modelData
        }
    }

    // Session lock (all screens, PAM).
    Lock { id: sessionLock }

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

    // qs ipc call popups toggle <workspaces|island|status>
    IpcHandler {
        target: "popups"
        function toggle(name: string): void { Popups.toggle(name) }
        function close(): void { Popups.close() }
    }

    // Dev mode only: qs ipc call share simulate <app> <target> | clear
    IpcHandler {
        target: "share"
        function simulate(app: string, target: string): void { if (Session.dev) Share.simulated = { app, target } }
        function clear(): void { Share.simulated = null }
    }

    // qs ipc call displays mode <extend|mirror|external|builtin> | apply | keep | revert | dump
    IpcHandler {
        target: "displays"
        function mode(m: string): void { Displays.setMode(m) }
        function apply(): void { Displays.apply() }
        function keep(): void { Displays.keep() }
        function revert(): void { Displays.revert() }
        function dump(): string { return JSON.stringify(Displays.draft.map(c => ({ n: c.name, w: c.w, h: c.h, x: c.x, y: c.y, off: c.disabled, mir: c.mirror, s: c.scale }))) }
    }

    // qs ipc call osd volume|brightness  (call after changing it from a keybind)
    IpcHandler {
        target: "osd"
        function volume(): void { Osd.showVolume() }
        function brightness(): void { Osd.showBrightness() }
    }

    // qs ipc call notifs clear | dnd true|false
    IpcHandler {
        target: "notifs"
        function clear(): void { Notifs.clearAll() }
        function dnd(on: bool): void { Notifs.dnd = on }
    }
}
