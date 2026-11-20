import QtQuick
import QtQuick.Layouts
import qs.config

// Settings › Launcher and edges: which screen edges open drawers, what the launcher searches,
// and the dock.
SettingsPage {
    title: "Launcher and edges"
    description: "The three screen edges, the launcher search and the dock."

    SettingHeading { text: "Edges" }

    SettingRow {
        label: "Left edge"
        description: "Opens the launcher drawer. The Arch logo and the keybind still work when off."
        Switch { on: Prefs.launcher.edgeLeft; onToggled: Prefs.launcher.edgeLeft = !on }
    }
    SettingRow {
        label: "Right edge"
        description: "Opens the notification drawer."
        Switch { on: Prefs.launcher.edgeRight; onToggled: Prefs.launcher.edgeRight = !on }
    }
    SettingRow {
        label: "Bottom edge"
        description: "Opens the dock."
        Switch { on: Prefs.launcher.edgeBottom; onToggled: Prefs.launcher.edgeBottom = !on }
    }
    SettingRow {
        label: "Dwell time"
        description: "How long the pointer rests on an edge before it opens."
        Segmented {
            readonly property var values: [100, 150, 250]
            options: ["100 ms", "150 ms", "250 ms"]
            index: values.indexOf(Prefs.launcher.edgeDwell)
            onPicked: i => Prefs.launcher.edgeDwell = values[i]
        }
    }
    SettingRow {
        label: "Ignore edges in fullscreen"
        description: "So games and video are not interrupted."
        Switch { on: Prefs.launcher.ignoreEdgesInFullscreen; onToggled: Prefs.launcher.ignoreEdgesInFullscreen = !on }
    }

    SettingHeading { text: "Launcher search" }

    SettingRow {
        label: "Apps"
        Switch { on: Prefs.launcher.searchApps; onToggled: Prefs.launcher.searchApps = !on }
    }
    SettingRow {
        label: "Files"
        description: "Files in your home folder, six levels deep. Hidden and ignored files are skipped."
        Switch { on: Prefs.launcher.searchFiles; onToggled: Prefs.launcher.searchFiles = !on }
    }
    SettingRow {
        label: "Calculator"
        description: "Type = followed by an expression."
        Switch { on: Prefs.launcher.calculator; onToggled: Prefs.launcher.calculator = !on }
    }
    SettingRow {
        label: "Clipboard history"
        description: "Recent text clips from cliphist, shown before you type."
        Switch { on: Prefs.launcher.clipboard; onToggled: Prefs.launcher.clipboard = !on }
    }

    SettingHeading { text: "Dock" }

    SettingRow {
        label: "Running-app dots"
        description: "A dot under apps that are open."
        Switch { on: Prefs.launcher.runningDots; onToggled: Prefs.launcher.runningDots = !on }
    }
    SettingRow {
        label: "Size"
        Segmented {
            readonly property var values: ["small", "medium", "large"]
            options: ["Small", "Medium", "Large"]
            index: values.indexOf(Prefs.launcher.dockSize)
            onPicked: i => Prefs.launcher.dockSize = values[i]
        }
    }
}
