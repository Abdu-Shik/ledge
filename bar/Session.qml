pragma Singleton
import Quickshell
import QtQuick

// Session actions. In dev mode (MYDE_DEV=1, set by dev/run-nested.sh) they only
// log, so testing in the nested session can never lock or suspend the real machine.
Singleton {
    readonly property bool dev: Quickshell.env("MYDE_DEV") === "1"

    function run(label, cmd) {
        if (dev) {
            console.log("[dev] " + label + ": would run " + JSON.stringify(cmd))
            return
        }
        Quickshell.execDetached(cmd)
    }

    function lock() { run("lock", ["loginctl", "lock-session"]) }
    function suspend() { run("suspend", ["systemctl", "suspend"]) }
    function reboot() { run("reboot", ["systemctl", "reboot"]) }
    function shutdown() { run("shutdown", ["systemctl", "poweroff"]) }
}
