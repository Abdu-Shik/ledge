import Quickshell
import QtQuick
import qs.components
import qs.config
import qs.services

// Tab switcher in the island header: the active tab shows its label, the others only an icon.
Row {
    id: root
    spacing: 4

    // Overview always; the others unless hidden in Settings › Island › Tabs.
    readonly property var tabs: [
        { id: "overview", label: "Overview", icon: "today" },
        { id: "performance", label: "Performance", icon: "speed" },
        { id: "wallpapers", label: "Wallpapers", icon: "wallpaper" }
    ].filter(t => Popups.islandTabShown(t.id))

    Repeater {
        model: root.tabs
        Rectangle {
            required property var modelData
            readonly property bool active: Popups.islandTab === modelData.id
            height: 30
            width: (active ? lbl.implicitWidth + 6 : 0) + glyph.implicitWidth + 20
            radius: 15
            color: active ? Theme.surface3 : (hover.hovered ? Theme.surface : "transparent")
            clip: true
            Behavior on width { NumberAnimation { duration: Theme.ms(180); easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Theme.ms(120) } }

            Icon {
                id: glyph
                anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                name: parent.modelData.icon
                color: parent.active || hover.hovered ? Theme.text : Theme.muted
                font.pixelSize: 18
            }
            Text {
                id: lbl
                anchors { left: glyph.right; leftMargin: 6; verticalCenter: parent.verticalCenter }
                text: parent.modelData.label
                color: Theme.text
                opacity: parent.active ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.ms(140) } }
                font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
            }
            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                onTapped: {
                    Popups.setIslandTab(parent.modelData.id)
                    // Pin it on the screen the tab was clicked on, whichever monitor has focus.
                    const here = QsWindow.window?.screen?.name ?? ""
                    if (Popups.pinned === "island" && here) Popups.pinnedScreen = here
                }
            }
        }
    }
}
