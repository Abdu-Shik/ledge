import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts

GridLayout {
    width: parent.width
    columns: 3
    columnSpacing: 10
    rowSpacing: 10

    Repeater {
        model: 6

        Rectangle {
            id: card
            required property int index
            readonly property int wsId: index + 1
            readonly property var ws: Hyprland.workspaces.values.find(w => w.id === wsId) ?? null
            readonly property bool active: Hyprland.focusedWorkspace?.id === wsId
            readonly property int count: ws ? ws.toplevels.values.length : 0
            readonly property string firstTitle: count > 0 ? (ws.toplevels.values[0].title ?? "") : ""

            Layout.fillWidth: true
            Layout.preferredHeight: 84
            radius: 14
            color: hover.hovered ? "#1d2024" : Theme.surface
            border.width: 2
            border.color: active ? Theme.accent : "transparent"

            ColumnLayout {
                anchors { fill: parent; margins: 10 }
                spacing: 2
                Text {
                    text: card.wsId
                    color: card.active ? Theme.accent : Theme.text
                    font { family: Theme.fontNum; pixelSize: 20; weight: Font.DemiBold }
                }
                Item { Layout.fillHeight: true }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: card.count === 0 ? "empty" : (card.firstTitle !== "" ? card.firstTitle : card.count + " windows")
                    color: Theme.text
                    font { family: Theme.font; pixelSize: 12; weight: Font.Medium }
                }
                Text {
                    text: card.count === 0 ? "" : (card.count === 1 ? "1 window" : card.count + " windows")
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: 11 }
                }
            }

            HoverHandler { id: hover }
            TapHandler { onTapped: Hypr.focusWorkspace(card.wsId) }
        }
    }
}
