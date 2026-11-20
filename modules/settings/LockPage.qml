import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import qs.config

// Settings › Lock and login: what the lockscreen shows, and what the login greeter remembers.
SettingsPage {
    id: page

    title: "Lock and login"
    description: "The lockscreen and the login screen."

    // pam_faillock settings are system-wide (root-owned); shown, not edited.
    FileView {
        id: faillock
        path: "/etc/security/faillock.conf"
        printErrors: false
        blockLoading: true
        // Edited with sudo while the shell runs; show the new values without a restart.
        watchChanges: true
        onFileChanged: reload()
        onLoaded: page.conf = text()
    }
    // Copied on each load: text() is a call, so bindings on it would not update.
    property string conf: ""
    function faillockValue(key, fallback) {
        const m = conf.match(new RegExp("^\\s*" + key + "\\s*=\\s*(\\d+)", "m"))
        return m ? Number(m[1]) : fallback
    }
    readonly property int deny: faillockValue("deny", 3)
    readonly property int unlockTime: faillockValue("unlock_time", 600)

    // Fingerprint unlock needs fprintd; none of it exists here yet.
    property bool hasFprint: false
    Process {
        running: true
        command: ["sh", "-c", "command -v fprintd-verify >/dev/null && echo yes"]
        stdout: StdioCollector { onStreamFinished: page.hasFprint = text.trim() === "yes" }
    }

    SettingHeading { text: "Lockscreen" }

    SettingRow {
        label: "Wallpaper blur"
        Segmented {
            readonly property var values: ["light", "medium", "strong"]
            options: ["Light", "Medium", "Strong"]
            index: values.indexOf(Prefs.lock.blur)
            onPicked: i => Prefs.lock.blur = values[i]
        }
    }
    SettingRow {
        label: "Show media controls"
        Switch { on: Prefs.lock.media; onToggled: Prefs.lock.media = !on }
    }
    SettingRow {
        label: "Show weather"
        description: "Needs a network request (wttr.in). Off skips it."
        Switch { on: Prefs.lock.weather; onToggled: Prefs.lock.weather = !on }
    }
    SettingRow {
        label: "Show notifications"
        description: "App names and counts only, never the content."
        Switch { on: Prefs.lock.notifications; onToggled: Prefs.lock.notifications = !on }
    }
    SettingRow {
        label: "Fingerprint unlock"
        description: page.hasFprint
            ? "fprintd is installed; enable pam_fprintd for the login PAM service to use it."
            : "Not available: fprintd is not installed."
        opacity: 0.6
        Switch { on: false; locked: false; enabled: false }
    }

    SettingHeading { text: "Login" }

    SettingRow {
        label: "Remember last user"
        description: "Off starts the login screen on the first user."
        Switch { on: Prefs.lock.rememberUser; onToggled: Prefs.lock.rememberUser = !on }
    }
    SettingRow {
        label: "Remember last session"
        description: "Off starts on Hyprland."
        Switch { on: Prefs.lock.rememberSession; onToggled: Prefs.lock.rememberSession = !on }
    }
    SettingRow {
        label: "Lock out after"
        description: "Failed attempts before a " + Math.round(page.unlockTime / 60)
            + " min wait. Set by pam_faillock in /etc/security/faillock.conf (needs root)."
        Text {
            text: page.deny + " attempts"
            color: Theme.textSoft
            font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.Medium }
        }
    }
}
