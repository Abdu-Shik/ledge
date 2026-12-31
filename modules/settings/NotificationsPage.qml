import QtQuick
import QtQuick.Layouts
import qs.config
import qs.services

// Settings › Notifications: Do Not Disturb, and how long and how many toasts stay on screen.
SettingsPage {
    title: "Notifications"
    description: "Toasts, Do Not Disturb and what stays on screen."

    SettingHeading { text: "Do Not Disturb" }

    SettingRow {
        label: "Do Not Disturb"
        description: Notifs.dndUntil > 0 ? "On until " + Qt.formatTime(new Date(Notifs.dndUntil), "HH:mm") + "." : "Toasts go straight to the drawer."
        PillButton { text: "For 1 hour"; visible: Notifs.dndUntil === 0; onActivated: Notifs.dndFor(60) }
        Switch {
            on: Notifs.dnd
            onToggled: Notifs.dnd = !Notifs.dnd
        }
    }

    SettingRow {
        label: "Silence during screen share"
        description: "Keeps toasts out of shared screens."
        Switch {
            on: Prefs.notifications.silenceWhileSharing
            onToggled: Prefs.notifications.silenceWhileSharing = !on
        }
    }

    SettingRow {
        label: "Silence in fullscreen"
        description: "Keeps toasts off videos and games. Critical ones still show."
        Switch {
            on: Prefs.notifications.silenceInFullscreen
            onToggled: Prefs.notifications.silenceInFullscreen = !on
        }
    }

    SettingHeading { text: "History" }

    SettingRow {
        label: "Keep history after restart"
        description: "Saves notification text on this computer, unencrypted, for up to 7 days. Off deletes it."
        Switch {
            on: Prefs.notifications.keepHistory
            onToggled: Prefs.notifications.keepHistory = !on
        }
    }

    SettingHeading { text: "Toasts" }

    SettingRow {
        label: "Hide after"
        description: "Normal toasts only, when the app sets no time of its own."
        Segmented {
            options: ["4 s", "6 s", "10 s"]
            index: [4000, 6000, 10000].indexOf(Prefs.notifications.toastTimeout)
            onPicked: i => Prefs.notifications.toastTimeout = [4000, 6000, 10000][i]
        }
    }

    SettingRow {
        label: "Visible at once"
        description: "Extra toasts collapse into a +N pill."
        Segmented {
            options: ["3", "4", "5"]
            index: [3, 4, 5].indexOf(Prefs.notifications.maxToasts)
            onPicked: i => Prefs.notifications.maxToasts = [3, 4, 5][i]
        }
    }

    SettingRow {
        label: "Pause on hover"
        description: "Stops the time-left line while you read."
        Switch {
            on: Prefs.notifications.pauseOnHover
            onToggled: Prefs.notifications.pauseOnHover = !on
        }
    }

    SettingRow {
        label: "Critical toasts"
        description: "Stay until dismissed."
        Text {
            text: "Always on"
            color: Theme.muted
            font { family: Theme.font; pixelSize: Theme.fsCaption }
        }
        Switch { locked: true }
    }
}
