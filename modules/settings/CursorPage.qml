import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// Settings › Appearance › Cursor: the pointer's colours and size. Two styles follow the palette,
// the rest are fixed. theme/cursor/cursor.py builds and applies them (through Colors.qml).
SettingsPage {
    id: page

    parentTitle: "Appearance"
    title: "Cursor"
    description: "Pointer colours and size. Hyprland and new windows switch at once; open GTK and X11 apps after a restart."

    // The palette as theme/apply.py gets it: dark surface and primary.
    readonly property color dark: Colors.get("surface", Theme.bg)
    readonly property color primary: Colors.get("primary", Theme.accent)

    // id -> [name, fill, outline, spinner]. The fixed colours must match FIXED in cursor.py.
    readonly property var styles: ({
        palette: ["Match palette", dark, primary, primary],
        inverted: ["Palette, inverted", primary, dark, primary],
        classic: ["Classic", "#000000", "#ffffff", "#000000"],
        ice: ["Ice", "#ffffff", "#000000", "#ffffff"],
        amber: ["Amber", "#ff8300", "#ffffff", "#ff8300"],
        graphite: ["Graphite", "#2a2d33", "#d5d9de", "#2a2d33"],
        rose: ["Rose", "#f2a5b8", "#1a1214", "#f2a5b8"],
        sky: ["Sky", "#8ab4ff", "#0b1220", "#8ab4ff"],
        mint: ["Mint", "#a7d9a1", "#0b120c", "#a7d9a1"],
        lavender: ["Lavender", "#c8b6ff", "#140f1f", "#c8b6ff"]
    })
    readonly property string current: styles[Prefs.appearance.cursorStyle] ? Prefs.appearance.cursorStyle : "palette"
    readonly property var cur: styles[current]
    readonly property var sizes: [24, 32, 48, 64]

    // Every main shape in the chosen colours.
    Tile {
        Layout.fillWidth: true
        radius: 14
        implicitHeight: previewCol.implicitHeight + 28

        ColumnLayout {
            id: previewCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: page.cur[0]
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                }
                Text {
                    text: Prefs.appearance.cursorSize + " px"
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fsBody }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: shapes.implicitHeight + 32
                radius: 12
                // A white cursor needs a lighter stage to show its outline.
                color: page.current === "ice" ? Qt.lighter(Theme.surface3, 1.35) : Theme.surface2

                RowLayout {
                    id: shapes
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 20; rightMargin: 20 }

                    Repeater {
                        model: [["left_ptr", "Pointer"], ["hand2", "Link"], ["xterm", "Text"],
                                ["left_ptr_watch/left_ptr_watch-01", "Busy"], ["sb_h_double_arrow", "Resize"], ["move", "Move"]]
                        ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 6
                            CursorGlyph {
                                Layout.alignment: Qt.AlignHCenter
                                shape: parent.modelData[0]
                                size: 52
                                fill: page.cur[1]
                                outline: page.cur[2]
                                spinner: page.cur[3]
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: parent.modelData[1]
                                color: Theme.muted
                                font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.Medium }
                            }
                        }
                    }
                }
            }
        }
    }

    SettingHeading { text: "Follows the palette" }
    StyleGrid {
        label: "From the accent"
        description: "Changes with the wallpaper, or with the fixed accent in Appearance."
        ids: ["palette", "inverted"]
    }

    SettingHeading { text: "Fixed" }
    StyleGrid {
        label: "Colourways"
        description: "Stay the same whatever the accent."
        ids: ["classic", "ice", "amber", "graphite", "rose", "sky", "mint", "lavender"]
    }

    SettingHeading { text: "Size" }
    SettingRow {
        label: "Size"
        description: "Larger sizes suit high-resolution screens."
        Segmented {
            options: page.sizes.map(s => s + " px")
            index: page.sizes.indexOf(Prefs.appearance.cursorSize)
            onPicked: i => Prefs.appearance.cursorSize = page.sizes[i]
        }
    }

    // A row of style tiles under a label, wrapping onto more lines.
    component StyleGrid: Tile {
        id: grid
        property string label
        property string description
        property var ids: []

        Layout.fillWidth: true
        radius: 14
        implicitHeight: gridCol.implicitHeight + 26

        ColumnLayout {
            id: gridCol
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 14; rightMargin: 14; topMargin: 12 }
            spacing: 10

            ColumnLayout {
                spacing: 2
                Text {
                    text: grid.label
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: grid.description
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fsBody }
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: grid.ids
                    Rectangle {
                        id: tile
                        required property string modelData
                        readonly property var st: page.styles[modelData]
                        readonly property bool on: page.current === modelData
                        width: 104
                        height: 80
                        radius: 12
                        color: on ? Theme.surface3 : tileHover.hovered ? Qt.lighter(Theme.surface2, 1.15) : Theme.surface2
                        border.width: on ? 2 : 0
                        border.color: Theme.accent

                        ColumnLayout {
                            anchors { fill: parent; topMargin: 10; bottomMargin: 8 }
                            spacing: 4
                            CursorGlyph {
                                Layout.alignment: Qt.AlignHCenter
                                size: 34
                                fill: tile.st[1]
                                outline: tile.st[2]
                                spinner: tile.st[3]
                            }
                            Item { Layout.fillHeight: true }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.maximumWidth: tile.width - 8
                                elide: Text.ElideRight
                                text: tile.st[0]
                                color: tile.on ? Theme.text : Theme.muted
                                font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.Medium }
                            }
                        }
                        HoverHandler { id: tileHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: Prefs.appearance.cursorStyle = tile.modelData }
                    }
                }
            }
        }
    }
}
