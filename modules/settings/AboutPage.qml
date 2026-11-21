import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import qs.config

// Settings › About: what is running and where its files live, plus a reset of every setting.
SettingsPage {
    id: page

    title: "About"
    description: "What is running and where its files live."

    // The shell's own folder: shell.qml sits at the root of the ledge checkout.
    readonly property string shellDir: Quickshell.shellDir
    property string shellVersion: ""
    property string qsVersion: ""
    property string hyprVersion: ""

    // ledge has no releases yet: the checkout's commit and date stand in for a version.
    Process {
        running: true
        command: ["git", "-C", page.shellDir, "log", "-1", "--format=%h · %cs"]
        stdout: StdioCollector { onStreamFinished: page.shellVersion = text.trim() }
    }
    Process {
        running: true
        command: ["qs", "--version"]
        // "Quickshell 0.3.2 (revision 4f508be…, …)"
        stdout: StdioCollector {
            onStreamFinished: {
                const m = text.match(/Quickshell\s+(\S+)(?:\s+\(revision\s+([0-9a-f]{7}))?/)
                page.qsVersion = m ? m[1] + (m[2] ? " · " + m[2] : "") : text.trim()
            }
        }
    }
    Process {
        running: true
        command: ["hyprctl", "version", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { page.hyprVersion = JSON.parse(text).tag ?? "" } catch (e) { page.hyprVersion = "" }
            }
        }
    }

    component Value: Text {
        color: Theme.textSoft
        font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.Medium }
    }

    SettingHeading { text: "Shell" }

    SettingRow {
        label: "ledge"
        description: page.shellDir
        Value { text: page.shellVersion || "Unknown" }
    }
    SettingRow {
        label: "Quickshell"
        Value { text: page.qsVersion || "Unknown" }
    }
    SettingRow {
        label: "Compositor"
        Value { text: "Hyprland" + (page.hyprVersion ? " " + page.hyprVersion.replace(/^v/, "") : "") }
    }
    SettingRow {
        label: "Config folder"
        description: Prefs.dir.replace(Quickshell.env("HOME"), "~") + ". settings.json there applies when saved by hand."
        PillButton {
            text: "Open"
            onActivated: Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && xdg-open "$1"', "_", Prefs.dir])
        }
    }

    SettingHeading { text: "Reset" }

    SettingRow {
        id: reset
        // First press arms it for a few seconds; a second press resets. No dialog.
        property bool armed: false
        label: "Reset all settings"
        description: armed ? "Press again to reset. Keys and Hyprland files are not touched."
                           : "Returns every setting on these pages to its default."
        Timer { id: disarm; interval: 4000; onTriggered: reset.armed = false }
        PillButton {
            text: reset.armed ? "Reset now" : "Reset…"
            onActivated: {
                if (!reset.armed) { reset.armed = true; disarm.restart(); return }
                reset.armed = false
                disarm.stop()
                Prefs.resetAll()
            }
        }
    }
}
