import Quickshell
import Quickshell.Services.Pipewire
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// Sound page of quick settings: output, microphone and per-app volume.
ColumnLayout {
    id: root
    spacing: 12

    component Device: ListRow {
        required property var modelData
        property bool current: false
        icon: Sound.icon(modelData)
        title: Sound.label(modelData)
        subtitle: Sound.where(modelData)
        mark: current ? "check" : ""
    }

    SectionLabel { text: "Output" }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        VolumeSlider { Layout.fillWidth: true; node: Sound.sink }
        Card {
            visible: Sound.sinks.length > 0
            Repeater {
                model: ScriptModel { values: Sound.sinks }
                Device { current: modelData.id === Sound.sink?.id; onActivated: Pipewire.preferredDefaultAudioSink = modelData }
            }
        }
    }

    SectionLabel { visible: Sound.sources.length > 0; text: "Microphone" }
    ColumnLayout {
        visible: Sound.sources.length > 0
        Layout.fillWidth: true
        spacing: 8
        VolumeSlider { Layout.fillWidth: true; node: Sound.source; iconOn: "mic"; iconMuted: "mic_off" }
        Card {
            Repeater {
                model: ScriptModel { values: Sound.sources }
                Device { current: modelData.id === Sound.source?.id; onActivated: Pipewire.preferredDefaultAudioSource = modelData }
            }
        }
    }

    SectionLabel { visible: Sound.streams.length > 0; text: "Apps playing" }
    ColumnLayout {
        visible: Sound.streams.length > 0
        Layout.fillWidth: true
        spacing: 8
        Repeater {
            model: ScriptModel { values: Sound.streams }
            RowLayout {
                id: app
                required property var modelData
                Layout.fillWidth: true
                spacing: 12
                Text {
                    Layout.preferredWidth: 92
                    leftPadding: 4
                    elide: Text.ElideRight
                    text: Sound.appName(app.modelData)
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.fsLead; weight: Font.Medium }
                }
                VolumeSlider { Layout.fillWidth: true; node: app.modelData; small: true; fill: Theme.dim; ink: Theme.text }
            }
        }
    }
}
