import QtQuick
import qs.config
import qs.services

// Island popup body. The tab strip lives in the notch header (IslandTabs); this shows the
// active tab and takes its height, so the notch grows or shrinks with the content.
// While recording, a card with Stop sits on top of every tab.
Item {
    id: root
    width: parent.width
    height: tabs.y + current.implicitHeight

    readonly property string tab: Popups.islandTab
    readonly property Item current: tab === "performance" ? perf : (tab === "wallpapers" ? wall : overview)

    RecordingCard {
        id: card
        visible: Capture.recording
        width: parent.width
    }

    Item {
        id: tabs
        width: parent.width
        y: card.visible ? card.height + 10 : 0
        height: root.current.implicitHeight

        IslandOverview {
            id: overview
            opacity: root.tab === "overview" ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.ms(160) } }
        }
        IslandPerformance {
            id: perf
            opacity: root.tab === "performance" ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.ms(160) } }
        }
        IslandWallpapers {
            id: wall
            opacity: root.tab === "wallpapers" ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.ms(160) } }
        }
    }
}
