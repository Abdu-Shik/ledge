import Quickshell.Services.Pipewire
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config

// One volume row per app that is playing audio (PipeWire playback streams).
ColumnLayout {
    id: root

    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream && n.audio && n.properties["media.class"] === "Stream/Output/Audio")
    PwObjectTracker { objects: root.streams }

    spacing: 10

    function appName(n) {
        return n.properties["application.name"] || n.nickname || n.description || n.name
    }
    function detail(n) { return n.properties["media.name"] || "" }

    Text {
        visible: root.streams.length === 0
        text: "No app is playing audio"
        color: Theme.muted
        font { family: Theme.font; pixelSize: Theme.fsLabel }
    }

    Repeater {
        model: root.streams

        ColumnLayout {
            id: row
            required property var modelData
            Layout.fillWidth: true
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.appName(row.modelData)
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                }
                Text {
                    Layout.maximumWidth: 150
                    elide: Text.ElideRight
                    visible: text !== "" && text !== root.appName(row.modelData)
                    text: root.detail(row.modelData)
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fsCaption }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Icon {
                    name: row.modelData.audio.muted ? "volume_off" : "volume_up"
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: row.modelData.audio.muted = !row.modelData.audio.muted }
                }
                LevelBar {
                    Layout.fillWidth: true
                    value: Math.min(1, row.modelData.audio.volume)
                    onMoved: v => row.modelData.audio.volume = v
                    onScrolled: d => row.modelData.audio.volume = Math.max(0, Math.min(1, row.modelData.audio.volume + d * 0.05))
                }
                Text {
                    Layout.preferredWidth: 34
                    horizontalAlignment: Text.AlignRight
                    text: Math.round(row.modelData.audio.volume * 100)
                    color: Theme.muted
                    font { family: Theme.fontNum; pixelSize: Theme.fsBody }
                }
            }
        }
    }
}
