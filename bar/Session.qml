pragma Singleton
import Quickshell
import QtQuick

// Session actions. In dev mode (LEDGE_DEV=1, set by dev/run-nested.sh) they only
// log, so testing in the nested session can never lock or suspend the real machine.
Singleton {
    readonly property bool dev: Quickshell.env("LEDGE_DEV") === "1"

    function run(label, cmd) {
        if (dev) {
            console.log("[dev] " + label + ": would run " + JSON.stringify(cmd))
            return
        }
        Quickshell.execDetached(cmd)
    }

    // Locking is handled in-process by Lock.qml, and is safe in the nested session too.
    signal lockRequested()
    function lock() { lockRequested() }
    function suspend() { run("suspend", ["systemctl", "suspend"]) }
    // force: go ahead despite logind block inhibitors (the power page lists them first).
    function reboot(force) { run("reboot", ["systemctl", "reboot"].concat(force ? ["-i"] : [])) }
    function shutdown(force) { run("shutdown", ["systemctl", "poweroff"].concat(force ? ["-i"] : [])) }
    function logout() {
        const id = Quickshell.env("XDG_SESSION_ID")
        run("logout", id ? ["loginctl", "terminate-session", id] : ["loginctl", "terminate-user", Quickshell.env("USER")])
    }
}
