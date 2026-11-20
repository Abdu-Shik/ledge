import QtQuick
import QtQuick.Layouts
import qs.config

// Settings › Bar: the left (workspaces) and right (status) notches.
SettingsPage {
    title: "Bar"
    description: "The left and right pills. The centre pill is the island."

    SettingHeading { text: "Left pill" }

    SettingRow {
        label: "Workspaces"
        description: "One dot per workspace; the active one is stretched."
        Switch { on: Prefs.bar.workspaces; onToggled: Prefs.bar.workspaces = !on }
    }
    SettingRow {
        label: "Workspaces shown"
        description: "Also the number of thumbnails in the workspaces popup."
        Segmented {
            readonly property var values: [4, 5, 6, 10]
            options: values.map(String)
            index: values.indexOf(Prefs.bar.workspaceCount)
            onPicked: i => Prefs.bar.workspaceCount = values[i]
        }
    }
    SettingRow {
        label: "Style"
        opacity: Prefs.bar.workspaces ? 1 : 0.5
        Segmented {
            options: ["Dots", "Numbers"]
            index: Prefs.bar.workspaceStyle === "numbers" ? 1 : 0
            onPicked: i => Prefs.bar.workspaceStyle = i === 1 ? "numbers" : "dots"
        }
    }
    SettingRow {
        label: "Hover shows previews"
        description: "Hovering the pill opens workspace thumbnails. Off means click only."
        Switch { on: Prefs.bar.workspacePreview; onToggled: Prefs.bar.workspacePreview = !on }
    }

    SettingHeading { text: "Right pill" }

    SettingRow {
        label: "Keyboard layout"
        description: "The layout code, like US. Shown only when more than one layout is set up."
        Switch { on: Prefs.bar.keyboardLayout; onToggled: Prefs.bar.keyboardLayout = !on }
    }

    SettingRow {
        label: "Wi-Fi"
        Switch { on: Prefs.bar.wifi; onToggled: Prefs.bar.wifi = !on }
    }
    SettingRow {
        label: "Bluetooth"
        Switch { on: Prefs.bar.bluetooth; onToggled: Prefs.bar.bluetooth = !on }
    }
    SettingRow {
        label: "Volume"
        Switch { on: Prefs.bar.volume; onToggled: Prefs.bar.volume = !on }
    }
    SettingRow {
        label: "Battery percentage"
        description: "The battery icon stays."
        Switch { on: Prefs.bar.batteryPercent; onToggled: Prefs.bar.batteryPercent = !on }
    }
    SettingRow {
        label: "Hover opens quick settings"
        description: "Off means click only."
        Switch { on: Prefs.bar.statusHover; onToggled: Prefs.bar.statusHover = !on }
    }
}
