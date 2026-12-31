import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config

// 60 px row inside a quick-settings card: icon, title, subtitle, then what `mark` / `chevron` /
// `removable` add on the right. Extra children (a switch) go after those.
Item {
    id: row
    property string icon
    property string title
    property string subtitle
    property color subtitleColor: Theme.muted
    property string mark: ""                // "check" / "lock" / ""
    property bool chevron: false
    property bool removable: false          // shows a bin while the pointer is on the row
    default property alias trailing: extra.data
    signal activated()
    signal removed()

    Layout.fillWidth: true
    implicitHeight: 60
    opacity: enabled ? 1 : 0.4

    Rectangle {
        id: hit
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; right: extra.left; margins: 4 }
        radius: 16
        color: hover.hovered ? Theme.surface2 : "transparent"

        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: row.activated() }

        RowLayout {
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            spacing: 14
            Icon { Layout.preferredWidth: 22; horizontalAlignment: Text.AlignHCenter; name: row.icon; font.pixelSize: 22 }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: row.title
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.fsLead; weight: Font.DemiBold }
                }
                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    elide: Text.ElideRight
                    text: row.subtitle
                    color: row.subtitleColor
                    font { family: Theme.font; pixelSize: Theme.fsLabel }
                }
            }
            Rectangle {
                visible: row.removable && hover.hovered
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                radius: 18
                color: binHover.hovered ? Theme.surface3 : "transparent"
                Icon { anchors.centerIn: parent; name: "delete"; color: binHover.hovered ? Theme.error : Theme.muted; font.pixelSize: 18 }
                HoverHandler { id: binHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: row.removed() }
            }
            Icon {
                visible: row.mark !== ""
                name: row.mark
                color: row.mark === "check" ? Theme.accent : Theme.muted
                font.pixelSize: row.mark === "check" ? 20 : 17
            }
            Icon { visible: row.chevron; name: "chevron_right"; color: Theme.muted; font.pixelSize: 20 }
        }
    }
    Row {
        id: extra
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
    }
}
