import QtQuick
import QtQuick.Layouts
import qs.config
import qs.services

// Settings › Appearance: accent colour, tile style, reduced motion and the wallpaper.
SettingsPage {
    id: page

    title: "Appearance"
    description: "Colour, surface style and wallpaper."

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
}
