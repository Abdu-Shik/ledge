import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import qs.config

// Icon tile used by the launcher's Pinned grid and its All apps grid.
Item {
    id: tile
    property var entry
    property bool selected: false
    signal clicked()
    signal menuRequested(real x, real y)

    Rectangle {
        anchors.fill: parent
        radius: 12
        color: tile.selected ? Theme.surface : (tileHover.hovered ? Qt.rgba(1, 1, 1, 0.04) : "transparent")
    }
    ColumnLayout {
        anchors { fill: parent; topMargin: 7; bottomMargin: 5; leftMargin: 2; rightMargin: 2 }
        spacing: 6
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 42
            Layout.preferredHeight: 42
            radius: 12
            color: Theme.surface2
            IconImage {
                anchors.centerIn: parent
                implicitSize: 28
                source: Quickshell.iconPath(tile.entry?.icon ?? "", "application-x-executable")
            }
        }
        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: tile.entry?.name ?? ""
            color: Theme.text
            font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.Medium }
        }
    }
    HoverHandler { id: tileHover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: tile.clicked() }
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: (p) => tile.menuRequested(p.position.x, p.position.y)
    }
}
