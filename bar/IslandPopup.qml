import Quickshell
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Layouts

RowLayout {
    id: root
    width: parent.width
    spacing: 16

    SystemClock { id: clock; precision: SystemClock.Minutes }

    // Date + month calendar
    ColumnLayout {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        spacing: 6

        Text {
            text: Qt.formatDateTime(clock.date, "HH:mm")
            color: Theme.text
            font { family: Theme.fontNum; pixelSize: 44; weight: Font.Medium }
        }
        Text {
            text: Qt.formatDate(clock.date, "dddd, d MMMM")
            color: Theme.muted
            font { family: Theme.font; pixelSize: 13 }
        }

        GridLayout {
            id: cal
            Layout.topMargin: 6
            Layout.fillWidth: true
            columns: 7
            columnSpacing: 2
            rowSpacing: 2

            readonly property int year: clock.date.getFullYear()
            readonly property int month: clock.date.getMonth()
            readonly property int offset: (new Date(year, month, 1).getDay() + 6) % 7   // Monday first
            readonly property int days: new Date(year, month + 1, 0).getDate()

            Repeater {
                model: ["M", "T", "W", "T", "F", "S", "S"]
                Text {
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.minimumWidth: 0
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData
                    color: Theme.muted
                    font { family: Theme.fontNum; pixelSize: 11 }
                }
            }
            Repeater {
                model: cal.offset + cal.days
                Rectangle {
                    required property int index
                    readonly property int day: index - cal.offset + 1
                    readonly property bool today: day === clock.date.getDate()
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.minimumWidth: 0
                    Layout.preferredHeight: 22
                    radius: 6
                    color: today ? Theme.accent : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: parent.day > 0 ? parent.day : ""
                        color: parent.today ? "#0b120c" : Theme.text
                        font { family: Theme.fontNum; pixelSize: 11; weight: parent.today ? Font.DemiBold : Font.Normal }
                    }
                }
            }
        }
    }

    // Media card
    Rectangle {
        id: media
        readonly property var player: Mpris.players.values[0] ?? null

        Layout.preferredWidth: 240
        Layout.preferredHeight: 128
        Layout.alignment: Qt.AlignTop
        radius: 18
        color: Theme.surface

        ColumnLayout {
            anchors { fill: parent; margins: 12 }
            spacing: 8

            RowLayout {
                spacing: 10
                Rectangle {
                    Layout.preferredWidth: 44
                    Layout.preferredHeight: 44
                    radius: 10
                    color: "#2a2d33"
                    clip: true
                    Image {
                        anchors.fill: parent
                        source: media.player?.trackArtUrl ?? ""
                        fillMode: Image.PreserveAspectCrop
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: media.player ? (media.player.trackTitle || "Unknown track") : "Nothing playing"
                        color: Theme.text
                        font { family: Theme.font; pixelSize: 13; weight: Font.DemiBold }
                    }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: media.player?.trackArtist ?? ""
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: 12 }
                    }
                }
            }

            Item { Layout.fillHeight: true }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 12
                opacity: media.player ? 1 : 0.35

                Icon {
                    name: "skip_previous"; filled: true
                    TapHandler { enabled: media.player?.canGoPrevious ?? false; onTapped: media.player.previous() }
                }
                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 18
                    color: Theme.text
                    Icon {
                        anchors.centerIn: parent
                        name: media.player?.isPlaying ? "pause" : "play_arrow"
                        filled: true
                        color: "#000000"
                        font.pixelSize: 20
                    }
                    TapHandler { enabled: media.player?.canTogglePlaying ?? false; onTapped: media.player.togglePlaying() }
                }
                Icon {
                    name: "skip_next"; filled: true
                    TapHandler { enabled: media.player?.canGoNext ?? false; onTapped: media.player.next() }
                }
            }
        }
    }
}
