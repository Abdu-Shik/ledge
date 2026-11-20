import QtQuick
import QtQuick.Layouts
import qs.config
import qs.services

// Settings › Power and session: which actions ask first, the countdown, and locking.
SettingsPage {
    title: "Power and session"
    description: "Confirmations, countdown and locking. Suspend never asks."

    SettingHeading { text: "Ask before" }

    SettingRow {
        label: "Log out"
        Switch { on: Prefs.power.confirmLogout; onToggled: Prefs.power.confirmLogout = !on }
    }
    SettingRow {
        label: "Restart"
        Switch { on: Prefs.power.confirmRestart; onToggled: Prefs.power.confirmRestart = !on }
    }
    SettingRow {
        label: "Shut down"
        Switch { on: Prefs.power.confirmShutdown; onToggled: Prefs.power.confirmShutdown = !on }
    }

    SettingRow {
        label: "Countdown"
        description: "Runs only when no app blocks the action. Blocking apps are always listed first."
        Segmented {
            options: ["5 s", "10 s", "20 s"]
            index: [5, 10, 20].indexOf(Prefs.power.countdown)
            onPicked: i => Prefs.power.countdown = [5, 10, 20][i]
        }
    }

    SettingHeading { text: "Locking" }

    SettingRow {
        label: "Lock before suspend"
        description: "Covers the lid, the power menu and idle suspend."
        Switch { on: Prefs.power.lockBeforeSuspend; onToggled: Prefs.power.lockBeforeSuspend = !on }
    }

    SettingRow {
        label: "Lock after idle"
        // -1 = Auto (the idle chain's own time), 0 = Never, else minutes.
        description: Prefs.power.idleLock < 0
            ? "Auto locks after " + Idle.span(Idle.times.lock) + (Idle.onBattery ? " on battery." : ", sooner on battery.")
            : Prefs.power.idleLock === 0 ? "Never locks on its own." : ""
        Segmented {
            readonly property var values: [-1, 5, 10, 15, 0]
            options: ["Auto", "5 min", "10 min", "15 min", "Never"]
            index: values.indexOf(Prefs.power.idleLock)
            onPicked: i => Prefs.power.idleLock = values[i]
        }
    }
}
