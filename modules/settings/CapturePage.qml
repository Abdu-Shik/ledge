import QtQuick
import QtQuick.Layouts
import qs.config

// Settings › Capture: screenshots and screen recording.
SettingsPage {
    title: "Capture"
    description: "Screenshots and screen recording."

    SettingHeading { text: "Screenshots" }

    SettingRow {
        label: "Close the island first"
        description: "Keeps it out of the image and gives the selection the keyboard."
        Switch { on: Prefs.capture.closeIsland; onToggled: Prefs.capture.closeIsland = !on }
    }
    SettingRow {
        label: "Include the cursor"
        Switch { on: Prefs.capture.includeCursor; onToggled: Prefs.capture.includeCursor = !on }
    }
    SettingRow {
        label: "Save to"
        description: "Folder for new screenshots. Created if missing."
        PathField {
            value: Prefs.capture.screenshotDir
            onAccepted: p => Prefs.capture.screenshotDir = p
        }
    }

    SettingHeading { text: "Recording" }

    SettingRow {
        label: "Sound"
        description: "What a recording captures. The record-with-sound keybind always records system sound."
        Segmented {
            readonly property var values: ["none", "system", "mic"]
            options: ["None", "System", "Mic"]
            index: values.indexOf(Prefs.capture.recordingSound)
            onPicked: i => Prefs.capture.recordingSound = values[i]
        }
    }
    SettingRow {
        label: "Save to"
        description: "Folder for new recordings. Created if missing."
        PathField {
            value: Prefs.capture.recordingDir
            onAccepted: p => Prefs.capture.recordingDir = p
        }
    }
}
