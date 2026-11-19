import Quickshell
import Quickshell.Services.UPower
import QtQuick

// Warns once per threshold while discharging (20 %, 10 %, 5 %); re-arms when charging or the
// level climbs back above a threshold. The warning is a normal notification, so DND and the
// notification center treat it like any other (critical ones still show during DND).
Item {
    id: root

    readonly property var dev: UPower.displayDevice
    // Dev only: qs ipc call battery simulate <percent|-1>
    property real simulated: -1
    // displayDevice is handed out before UPower has filled in its properties; until `ready`,
    // percentage reads 0 and would fire a bogus "0 %" warning at login.
    readonly property bool present: simulated >= 0 || ((dev?.ready ?? false) && (dev?.isPresent ?? false))
    readonly property bool discharging: simulated >= 0 || UPower.onBattery
    readonly property real percent: simulated >= 0 ? simulated
        : Math.round((dev?.percentage ?? 1) <= 1 ? (dev?.percentage ?? 1) * 100 : dev.percentage)

    readonly property var thresholds: [20, 10, 5]
    property int warned: 101     // lowest threshold already announced

    function check() {
        if (!present || !discharging) { warned = 101; return }
        for (const t of thresholds) {
            if (percent <= t && warned > t) {
                warned = t
                Quickshell.execDetached(["notify-send", "-a", "Battery", "-u", t <= 10 ? "critical" : "normal",
                    "-i", "battery-caution", "Battery " + (t <= 10 ? "very low" : "low"),
                    percent + "% remaining. Plug in the charger."])
                return
            }
        }
        // Climbed back above a threshold (e.g. after a short charge): re-arm it.
        const level = thresholds.filter(t => percent <= t).reduce((m, t) => Math.min(m, t), 101)
        if (level > warned) warned = level
    }

    onPercentChanged: check()
    onDischargingChanged: check()
    onPresentChanged: check()
    Component.onCompleted: check()
}
