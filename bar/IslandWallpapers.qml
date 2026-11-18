import QtQuick
import QtQuick.Layouts

// Wallpapers tab: thumbnail grid of ~/Pictures/Wallpapers. Click applies it on every screen.
ColumnLayout {
    id: root
    width: parent.width
    spacing: 8

    readonly property int cols: 4

    Text {
        visible: Wallpapers.folder.count === 0
        Layout.fillWidth: true
        Layout.topMargin: 40
        horizontalAlignment: Text.AlignHCenter
        text: "No images in ~/Pictures/Wallpapers"
        color: Theme.muted
        font { family: Theme.font; pixelSize: Theme.fsLabel }
    }

    Flickable {
        id: flick
        visible: Wallpapers.folder.count > 0
        Layout.fillWidth: true
        Layout.preferredHeight: 272
        contentHeight: grid.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Grid {
            id: grid
            width: parent.width
            columns: root.cols
            spacing: 8

            Repeater {
                model: Wallpapers.folder
                Rectangle {
                    required property string filePath
                    required property string fileName
                    readonly property bool current: filePath === Wallpapers.current
                    width: (grid.width - grid.spacing * (root.cols - 1)) / root.cols
                    height: width * 0.62
                    radius: 12
                    color: Theme.surface
                    clip: true

                    Image {
                        anchors.fill: parent
                        source: "file://" + parent.filePath
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize: Qt.size(240, 150)
                        opacity: hover.hovered || parent.current ? 1 : 0.8
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: "transparent"
                        border { width: parent.current ? 2 : 0; color: Theme.accent }
                    }
                    HoverHandler { id: hover }
                    TapHandler { onTapped: Wallpapers.set(parent.filePath) }
                }
            }
        }
    }
}
