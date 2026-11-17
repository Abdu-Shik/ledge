import QtQuick
import QtQuick.Layouts

// Labelled dropdown. `options` is a list of display strings; `index` the selected one.
// The list opens inside the window (no popup surface), above its siblings.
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
        font { family: Theme.font; pixelSize: 12 }
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 40

        Rectangle {
            id: button
            anchors.fill: parent
            radius: 10
            color: "#1e222a"
            border.width: 1
            border.color: sel.open ? Theme.accent : "#2c313b"

            RowLayout {
                anchors { fill: parent; leftMargin: 12; rightMargin: 8 }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: sel.index >= 0 && sel.index < sel.options.length ? sel.options[sel.index] : "—"
                    color: Theme.text
                    font { family: Theme.font; pixelSize: 13; weight: Font.Medium }
                }
                Icon { name: sel.open ? "expand_less" : "expand_more"; color: Theme.muted; font.pixelSize: 18 }
            }
            TapHandler { onTapped: sel.open = !sel.open }
        }

        Rectangle {
            visible: sel.open
            y: button.height + 4
            width: parent.width
            height: Math.min(sel.options.length, 6) * 34 + 8
            radius: 10
            color: "#23272f"
            border.width: 1
            border.color: "#2c313b"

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
                        font { family: Theme.font; pixelSize: 13; weight: index === sel.index ? Font.DemiBold : Font.Medium }
                    }
                    TapHandler {
                        onTapped: { sel.open = false; sel.picked(index) }
                    }
                }
            }
        }
    }
}
