import QtQuick
import QtQuick.Layouts

// Island popup: tab strip over Overview / Performance / Wallpapers.
// Wallpapers pins the popup open (see Popups.pinned) so it survives the pointer leaving.
ColumnLayout {
    id: root
    width: parent.width
    spacing: 10

    readonly property var tabs: [
        { id: "overview", label: "Overview", icon: "today" },
        { id: "performance", label: "Performance", icon: "monitoring" },
        { id: "wallpapers", label: "Wallpapers", icon: "wallpaper" }
    ]
    readonly property string tab: Popups.islandTab

    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: root.tabs
            Rectangle {
                required property var modelData
                readonly property bool active: root.tab === modelData.id
                Layout.preferredHeight: 30
                Layout.preferredWidth: label.implicitWidth + 44
                radius: 15
                color: active ? Theme.surface3 : (hover.hovered ? Theme.surface : "transparent")
                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    Icon { name: parent.parent.modelData.icon; color: parent.parent.active ? Theme.text : Theme.muted; font.pixelSize: Theme.fsLead }
                    Text {
                        id: label
                        text: parent.parent.modelData.label
                        color: parent.parent.active ? Theme.text : Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                    }
                }
                HoverHandler { id: hover }
                TapHandler { onTapped: Popups.setIslandTab(parent.modelData.id) }
            }
        }
    }

    // Fixed height so the layer window never resizes when switching tabs.
    StackLayout {
        Layout.fillWidth: true
        Layout.preferredHeight: 300
        currentIndex: Math.max(0, root.tabs.findIndex(t => t.id === root.tab))

        Flickable {
            clip: true
            contentHeight: overview.height
            boundsBehavior: Flickable.StopAtBounds
            IslandOverview { id: overview }
        }
        Flickable {
            clip: true
            contentHeight: perf.height
            boundsBehavior: Flickable.StopAtBounds
            IslandPerformance { id: perf }
        }
        Flickable {
            clip: true
            contentHeight: wall.height
            boundsBehavior: Flickable.StopAtBounds
            IslandWallpapers { id: wall }
        }
    }
}
