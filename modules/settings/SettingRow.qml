import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config

// One setting: label and optional description on the left, its control(s) on the right.
// SettingRow { label: "…"; description: "…"; Segmented { … } }
// `dot` adds a status dot before the label (device rows in Network and Bluetooth).
Tile {
    id: row

    property string label
    property string description
    property color dot: "transparent"
    default property alias control: slot.data

    Layout.fillWidth: true
    radius: 14
    implicitHeight: Math.max(58, body.implicitHeight + 20)

    RowLayout {
        id: body
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 14; rightMargin: 14 }
        spacing: 16

        Rectangle {
            visible: row.dot.a > 0
            Layout.preferredWidth: 8
            Layout.preferredHeight: 8
            radius: 4
            color: row.dot
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: row.label
                color: Theme.text
                font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
            }
            Text {
                Layout.fillWidth: true
                visible: text !== ""
                wrapMode: Text.Wrap
                text: row.description
                color: Theme.muted
                font { family: Theme.font; pixelSize: Theme.fsBody }
                lineHeight: 1.15
            }
        }

        RowLayout {
            id: slot
            spacing: 10
        }
    }
}
