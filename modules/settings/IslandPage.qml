import QtQuick
import QtQuick.Layouts
import qs.config

// Settings › Island: how the centre notch opens, which tabs it has, and what the closed notch
// may show beside the clock.
SettingsPage {
    title: "Island"
    description: "How the central notch opens, what it shows and what the closed notch may display."

    // "Always on" note plus a locked switch, for rows that cannot be turned off.
    component AlwaysOn: RowLayout {
        spacing: 10
        Text {
            text: "Always on"
            color: Theme.muted
            font { family: Theme.font; pixelSize: Theme.fsCaption }
        }
        Switch { locked: true }
    }

    SettingHeading { text: "Opening" }

    SettingRow {
        label: "Open on hover"
        description: "Off means a click (or the island keybind) opens it."
        Switch { on: Prefs.island.openOnHover; onToggled: Prefs.island.openOnHover = !on }
    }
    SettingRow {
        label: "Open delay"
        description: "How long the pointer rests before the island opens."
        opacity: Prefs.island.openOnHover ? 1 : 0.5
        Segmented {
            readonly property var values: [0, 150, 250, 400]
            options: ["None", "150 ms", "250 ms", "400 ms"]
            index: values.indexOf(Prefs.island.openDelay)
            onPicked: i => Prefs.island.openDelay = values[i]
        }
    }

    SettingHeading { text: "Tabs" }

    SettingRow {
        label: "Overview"
        description: "The home tab cannot be hidden."
        AlwaysOn {}
    }
    SettingRow {
        label: "Performance"
        description: "CPU, GPU, memory, storage and network. Polls only while visible."
        Switch { on: Prefs.island.performanceTab; onToggled: Prefs.island.performanceTab = !on }
    }
    SettingRow {
        label: "Wallpapers"
        description: "Carousel for switching wallpaper."
        Switch { on: Prefs.island.wallpapersTab; onToggled: Prefs.island.wallpapersTab = !on }
    }

    SettingHeading { text: "Overview tiles" }

    SettingRow {
        label: "Weather"
        description: "Off removes the weather block from the overview."
        Switch { on: Prefs.island.weather; onToggled: Prefs.island.weather = !on }
    }

    SettingHeading { text: "Closed notch" }

    SettingRow {
        label: "Date beside the time"
        description: "Shown in the left slot while nothing else is active."
        Switch { on: Prefs.island.date; onToggled: Prefs.island.date = !on }
    }
    SettingRow {
        label: "1  Screen sharing"
        description: "The orange dot while a screen is shared. Cannot be turned off."
        AlwaysOn {}
    }
    SettingRow {
        label: "2  Audio"
        description: "Bars, or the track title, while audio plays."
        Switch { on: Prefs.island.audioBars; onToggled: Prefs.island.audioBars = !on }
    }
    SettingRow {
        label: "3  Charging"
        description: "Dropped first when the two slots are full."
        Switch { on: Prefs.island.charging; onToggled: Prefs.island.charging = !on }
    }
    SettingRow {
        label: "Hold time"
        description: "How long an indicator stays after it stops."
        Segmented {
            readonly property var values: [0, 1500, 3000]
            options: ["Off", "1.5 s", "3 s"]
            index: values.indexOf(Prefs.island.holdTime)
            onPicked: i => Prefs.island.holdTime = values[i]
        }
    }
}
