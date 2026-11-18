import Quickshell
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Layouts

// Clock + week strip, media card, latest notification.
ColumnLayout {
    id: root
    width: parent.width
    spacing: 12

    SystemClock { id: clock; precision: SystemClock.Minutes }

    RowLayout {
        Layout.fillWidth: true
        spacing: 16

        // Time, date, current week
        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: 8

            Text {
                text: Qt.formatDateTime(clock.date, "HH:mm")
                color: Theme.text
                font { family: Theme.fontNum; pixelSize: Theme.fsDisplay; weight: Font.Medium; letterSpacing: -1 }
                lineHeight: 1
                lineHeightMode: Text.ProportionalHeight
            }
            Text {
                text: Qt.formatDate(clock.date, "dddd, d MMMM")
                color: Theme.muted
                font { family: Theme.font; pixelSize: Theme.fsLabel }
            }

            GridLayout {
                id: week
                Layout.topMargin: 4
                Layout.fillWidth: true
                columns: 7
                columnSpacing: 2
                rowSpacing: 2

                // Monday of the current week.
                readonly property date monday: {
                    const d = new Date(clock.date)
                    d.setDate(d.getDate() - ((d.getDay() + 6) % 7))
                    return d
                }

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
                        font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.Medium }
                    }
                }
                Repeater {
                    model: 7
                    Rectangle {
                        required property int index
                        readonly property date day: new Date(week.monday.getFullYear(), week.monday.getMonth(), week.monday.getDate() + index)
                        readonly property bool today: day.toDateString() === clock.date.toDateString()
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.minimumWidth: 0
                        Layout.preferredHeight: 26
                        radius: 6
                        color: today ? Theme.accent : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: parent.day.getDate()
                            color: parent.today ? Theme.accentInk : Theme.muted
                            font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: parent.today ? Font.DemiBold : Font.Medium }
                        }
                    }
                }
            }
        }

        // Media card
        Rectangle {
            id: media
            readonly property var player: Mpris.players.values[0] ?? null
            readonly property real length: player?.lengthSupported ? player.length : 0
            readonly property real progress: length > 0 ? Math.min(1, (player?.position ?? 0) / length) : 0

            Layout.preferredWidth: 240
            Layout.preferredHeight: implicitHeight
            Layout.alignment: Qt.AlignTop
            implicitHeight: mediaCol.implicitHeight + 24
            radius: 18
            color: Theme.surface

            // Position is not pushed by MPRIS; poll it while something plays and the popup is up.
            Timer {
                interval: 1000
                repeat: true
                running: media.visible && (media.player?.isPlaying ?? false)
                onTriggered: media.player.positionChanged()
            }

            ColumnLayout {
                id: mediaCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                spacing: 10

                RowLayout {
                    spacing: 10
                    Rectangle {
                        Layout.preferredWidth: 44
                        Layout.preferredHeight: 44
                        radius: 10
                        color: Theme.surface3
                        clip: true
                        Text {
                            anchors.centerIn: parent
                            visible: art.status !== Image.Ready
                            text: "Art"
                            color: Theme.muted
                            font { family: Theme.font; pixelSize: Theme.fsCaption }
                        }
                        Image {
                            id: art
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
                            font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                        }
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: media.player?.trackArtist ?? ""
                            color: Theme.muted
                            font { family: Theme.font; pixelSize: Theme.fsBody }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 4
                    radius: 2
                    color: Theme.track
                    Rectangle {
                        width: parent.width * media.progress
                        height: parent.height
                        radius: 2
                        color: Theme.text
                    }
                }

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 10
                    opacity: media.player ? 1 : 0.35

                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 16
                        color: "transparent"
                        Icon { anchors.centerIn: parent; name: "skip_previous"; filled: true }
                        TapHandler { enabled: media.player?.canGoPrevious ?? false; onTapped: media.player.previous() }
                    }
                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 16
                        color: Theme.text
                        Icon {
                            anchors.centerIn: parent
                            name: media.player?.isPlaying ? "pause" : "play_arrow"
                            filled: true
                            color: Theme.bg
                            font.pixelSize: Theme.fsTitle
                        }
                        TapHandler { enabled: media.player?.canTogglePlaying ?? false; onTapped: media.player.togglePlaying() }
                    }
                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 16
                        color: "transparent"
                        Icon { anchors.centerIn: parent; name: "skip_next"; filled: true }
                        TapHandler { enabled: media.player?.canGoNext ?? false; onTapped: media.player.next() }
                    }
                }
            }
        }
    }

    // Screen sharing banner
    Rectangle {
        visible: Share.active
        Layout.fillWidth: true
        Layout.preferredHeight: 50
        radius: 14
        color: Theme.attentionSurface

        RowLayout {
            anchors { fill: parent; leftMargin: 12; rightMargin: 10 }
            spacing: 10
            Rectangle { Layout.preferredWidth: 8; Layout.preferredHeight: 8; radius: 4; color: Theme.attention }
            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: Share.app + " is sharing " + Share.target
                color: Theme.attentionText
                font { family: Theme.font; pixelSize: Theme.fsLabel }
            }
            Rectangle {
                Layout.preferredHeight: 30
                Layout.preferredWidth: stopLabel.implicitWidth + 24
                radius: 15
                color: Theme.attention
                Text {
                    id: stopLabel
                    anchors.centerIn: parent
                    text: "Stop"
                    color: Theme.attentionInk
                    font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                }
                TapHandler { onTapped: Share.stop() }
            }
        }
    }

    // Latest notification
    Rectangle {
        id: latest
        readonly property var n: {
            const all = Notifs.all.values
            return all.length > 0 ? all[all.length - 1] : null
        }
        visible: n !== null
        Layout.fillWidth: true
        Layout.preferredHeight: 52
        radius: 14
        color: Theme.surface

        RowLayout {
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            spacing: 10
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: latest.n?.summary ?? ""
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: latest.n ? latest.n.appName + (latest.n.body ? " · " + latest.n.body : "") : ""
                    textFormat: Text.PlainText
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fsBody }
                }
            }
            Text {
                text: latest.n ? Notifs.ago(latest.n, clock.date.getTime()) : ""
                color: Theme.muted
                font { family: Theme.font; pixelSize: Theme.fsCaption }
            }
        }
    }
}
