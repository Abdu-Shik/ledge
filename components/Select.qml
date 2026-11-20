import QtQuick
import QtQuick.Layouts
import qs.config

// Labelled dropdown. `options` is a list of display strings; `index` the selected one.
// The list opens inside the window (no popup surface), above its siblings. If the Select sits in
// a layout, raise that layout too while `open` (z only orders siblings).
ColumnLayout {
    id: sel

    property string label
    property var options: []
    property int index: -1
    property bool open: false
    signal picked(int i)

    spacing: 6
    z: open ? 100 : 0
    Layout.fillWidth: true
    Layout.preferredWidth: 1

    Text {
        text: sel.label
        color: Theme.muted
        font { family: Theme.font; pixelSize: Theme.fsBody }
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 40

        Rectangle {
            id: button
            anchors.fill: parent
            radius: 10
            color: Theme.surface2
            border.width: 1
            border.color: sel.open ? Theme.accent : Theme.border

            RowLayout {
                anchors { fill: parent; leftMargin: 12; rightMargin: 8 }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: sel.index >= 0 && sel.index < sel.options.length ? sel.options[sel.index] : "—"
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.Medium }
                }
                Icon { name: sel.open ? "expand_less" : "expand_more"; color: Theme.muted; font.pixelSize: Theme.fsTitle }
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: sel.open = !sel.open }
        }

        Rectangle {
            visible: sel.open
            y: button.height + 4
            width: parent.width
            height: Math.min(sel.options.length, 6) * 34 + 8
            radius: 10
            color: Theme.surface3
            border.width: 1
            border.color: Theme.border

            // Swallow clicks on the list (and its padding) so they never reach what lies under it.
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

            ListView {
                anchors { fill: parent; margins: 4 }
                clip: true
                model: sel.options
                boundsBehavior: Flickable.StopAtBounds
                delegate: Rectangle {
                    required property string modelData
                    required property int index
                    width: ListView.view.width
                    height: 34
                    radius: 8
                    color: rowHover.hovered ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
                    HoverHandler { id: rowHover }
                    Text {
                        anchors { verticalCenter: parent.verticalCenter; left: parent.left; leftMargin: 8 }
                        text: modelData
                        color: index === sel.index ? Theme.accent : Theme.text
                        font { family: Theme.font; pixelSize: Theme.fsLabel; weight: index === sel.index ? Font.DemiBold : Font.Medium }
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: { sel.open = false; sel.picked(index) }
                    }
                }
            }
        }
    }
}
