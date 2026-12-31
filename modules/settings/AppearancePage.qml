import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// Settings › Appearance: accent colour, tile style, reduced motion, the cursor (its own page,
// CursorPage) and the wallpaper.
SettingsPage {
    id: page

    title: "Appearance"
    description: "Colour, surface style, cursor, wallpaper and night light."

    readonly property var swatches: [
        { name: "Green", color: "#a7d9a1" },
        { name: "Blue", color: "#8ab4ff" },
        { name: "Yellow", color: "#e8c37a" },
        { name: "Orange", color: "#f2a65a" }
    ]

    SettingHeading { text: "Colour" }

    SettingRow {
        label: "Accent source"
        description: "From wallpaper picks the accent whenever the wallpaper changes."
        Segmented {
            options: ["From wallpaper", "Fixed"]
            index: Theme.fixedAccent ? 1 : 0
            onPicked: i => Prefs.appearance.accentSource = i === 1 ? "fixed" : "wallpaper"
        }
    }

    SettingRow {
        label: "Fixed accent"
        description: "Used when the source is Fixed. Picking one switches the source to Fixed."
        Repeater {
            model: page.swatches
            Item {
                id: sw
                required property var modelData
                readonly property bool on: Theme.fixedAccent
                    && Prefs.appearance.accent.toLowerCase() === modelData.color
                implicitWidth: 36
                implicitHeight: 36

                // Selection ring with a gap, in the swatch's own colour.
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "transparent"
                    border.width: 2
                    border.color: sw.modelData.color
                    visible: sw.on
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 28
                    height: 28
                    radius: 14
                    color: sw.modelData.color
                    scale: swHover.hovered && !sw.on ? 1.08 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.ms(120) } }
                }
                HoverHandler { id: swHover; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        Prefs.appearance.accent = sw.modelData.color
                        Prefs.appearance.accentSource = "fixed"
                    }
                }
            }
        }
    }

    SettingHeading { text: "Surfaces" }

    SettingRow {
        label: "Tile depth"
        description: "Raised adds the faint top highlight and gradient to tiles."
        Segmented {
            options: ["Flat", "Raised"]
            index: Theme.raisedTiles ? 1 : 0
            onPicked: i => Prefs.appearance.tileDepth = i === 1 ? "raised" : "flat"
        }
    }

    SettingRow {
        label: "Reduce motion"
        description: "Follow system uses your desktop setting"
            + (Motion.systemAnimations ? " (animations on)." : " (animations off).")
        Segmented {
            options: ["Follow system", "Always"]
            index: Prefs.appearance.reduceMotion === "always" ? 1 : 0
            onPicked: i => Prefs.appearance.reduceMotion = i === 1 ? "always" : "system"
        }
    }

    SettingHeading { text: "Cursor" }

    SettingRow {
        label: "Cursor"
        description: "Colours and size of the pointer."
        CursorGlyph {
            readonly property bool inv: Prefs.appearance.cursorStyle === "inverted"
            readonly property color dark: Colors.get("surface", Theme.bg)
            readonly property color primary: Colors.get("primary", Theme.accent)
            readonly property var fixed: ({ classic: ["#000000", "#ffffff"], ice: ["#ffffff", "#000000"], amber: ["#ff8300", "#ffffff"],
                graphite: ["#2a2d33", "#d5d9de"], rose: ["#f2a5b8", "#1a1214"], sky: ["#8ab4ff", "#0b1220"],
                mint: ["#a7d9a1", "#0b120c"], lavender: ["#c8b6ff", "#140f1f"] })[Prefs.appearance.cursorStyle]
            size: 26
            fill: fixed ? fixed[0] : inv ? primary : dark
            outline: fixed ? fixed[1] : inv ? dark : primary
        }
        Text {
            text: ({ palette: "Match palette", inverted: "Palette, inverted" })[Prefs.appearance.cursorStyle]
                ?? (Prefs.appearance.cursorStyle.charAt(0).toUpperCase() + Prefs.appearance.cursorStyle.slice(1))
            color: Theme.textSoft
            font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium }
        }
        PillButton {
            text: "Choose…"
            onActivated: Popups.settingsSub = "cursor"
        }
    }

    SettingHeading { text: "Wallpaper" }

    SettingRow {
        label: "Current wallpaper"
        description: "Also changeable from the island Wallpapers tab."
        Rectangle {
            Layout.maximumWidth: 250
            implicitWidth: Math.min(250, file.implicitWidth + 24)
            implicitHeight: 30
            radius: 9
            color: Theme.surface2
            Text {
                id: file
                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideMiddle
                text: Wallpapers.current.split("/").pop()
                color: Theme.textSoft
                font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.Medium }
            }
        }
        PillButton {
            text: "Choose…"
            // The island's Wallpapers tab is the picker; opening it closes this window.
            onActivated: { Popups.setIslandTab("wallpapers"); Popups.pinned = "island" }
        }
    }

    SettingHeading { text: "Night light" }

    SettingRow {
        label: "Night light"
        description: !NightLight.scheduled ? "Warmer colours, easier on the eyes in the evening."
            : (NightLight.on ? "On until " + NightLight.clock(NightLight.to) : "Off until " + NightLight.clock(NightLight.from))
              + ". Switching it by hand lasts until then."
        Switch { on: NightLight.on; onToggled: NightLight.toggle() }
    }
    SettingRow {
        id: warmth
        label: "Warmth"
        description: NightLight.temperature + " K" + (NightLight.on ? "" : ". Turn night light on to see it.")
        // 6000 K (left, slightly warm) to 2500 K (right, very warm), in steps of 100.
        function put(k) { Prefs.nightLight.temperature = Math.max(2500, Math.min(6000, Math.round(k / 100) * 100)) }
        LevelBar {
            Layout.preferredWidth: 220
            value: (6000 - NightLight.temperature) / 3500
            onMoved: v => warmth.put(6000 - v * 3500)
            onScrolled: d => warmth.put(NightLight.temperature - d * 100)
        }
    }
    SettingRow {
        label: "Schedule"
        description: "Turns night light on and off at set times."
        Switch { on: Prefs.nightLight.schedule; onToggled: Prefs.nightLight.schedule = !on }
    }
    SettingRow {
        visible: Prefs.nightLight.schedule
        label: "On from"
        description: NightLight.from === NightLight.to ? "Both times are the same, so the schedule does nothing." : ""
        Stepper { text: NightLight.clock(NightLight.from); onStepped: d => Prefs.nightLight.from = (NightLight.from + d * 30 + 1440) % 1440 }
        Text { text: "to"; color: Theme.muted; font { family: Theme.font; pixelSize: Theme.fsBody } }
        Stepper { text: NightLight.clock(NightLight.to); onStepped: d => Prefs.nightLight.to = (NightLight.to + d * 30 + 1440) % 1440 }
    }
}
