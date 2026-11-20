import Quickshell.Services.Pipewire
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config

// Volume slider with a device picker: mute icon, slider, device name that opens a list below.
// Used for both the default output (sink) and input (source).
ColumnLayout {
    id: row

    property var node            // current default PwNode
    property var nodes: []       // selectable PwNodes
    property string iconOn: "volume_up"
    property string iconMuted: "volume_off"
    property string emptyLabel: "No device"
    property bool open: false
    signal picked(var node)

    Layout.fillWidth: true
    spacing: 12

    function deviceName(n) {
        if (!n) return row.emptyLabel
        return n.description || n.nickname || n.name
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        Icon {
            name: (row.node?.audio.muted ?? false) ? row.iconMuted : row.iconOn
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: if (row.node) row.node.audio.muted = !row.node.audio.muted }
        }
        LevelBar {
            Layout.fillWidth: true
            value: Math.min(1, row.node?.audio.volume ?? 0)
            onMoved: v => { if (row.node) row.node.audio.volume = v }
            onScrolled: d => { if (row.node) row.node.audio.volume = Math.max(0, Math.min(1, row.node.audio.volume + d * 0.05)) }
        }
        Rectangle {
            Layout.preferredHeight: 28
            Layout.preferredWidth: Math.min(label.implicitWidth + 36, 150)
            radius: 8
            color: Theme.surface3
            RowLayout {
                anchors { fill: parent; leftMargin: 8; rightMargin: 4 }
                spacing: 2
                Text {
                    id: label
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: row.deviceName(row.node)
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium }
                }
                Icon {
                    name: row.open ? "expand_less" : "expand_more"
                    color: Theme.muted
                    font.pixelSize: Theme.fsTitle
                }
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: row.open = !row.open }
        }
    }

    Repeater {
        model: row.open ? row.nodes : []

        Rectangle {
            required property var modelData
            readonly property bool current: modelData.id === row.node?.id
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            radius: 10
            color: rowHover.hovered ? Qt.rgba(1, 1, 1, 0.05) : "transparent"

            HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                onTapped: {
                    row.picked(parent.modelData)
                    row.open = false
                }
            }
            RowLayout {
                anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                spacing: 10
                Icon {
                    name: parent.parent.current ? "check" : ""
                    color: Theme.accent
                    Layout.preferredWidth: 16
                }
                Text {
                    Layout.fillWidth: true
                    text: row.deviceName(parent.parent.modelData)
                    elide: Text.ElideRight
                    color: parent.parent.current ? Theme.accent : Theme.text
                    font { family: Theme.font; pixelSize: Theme.fsLabel }
                }
            }
        }
    }
}
