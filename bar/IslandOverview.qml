import Quickshell
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Layouts

// Overview tab as a bento grid:
//   [ clock     ][ month calendar        ]
//   [ media                ][ notifications ]
// plus a screen-sharing banner on top while the screen is shared.
ColumnLayout {
    id: root
    width: parent.width
    spacing: 8

    SystemClock { id: clock; precision: SystemClock.Minutes }

    // Width of the narrow column (clock, notifications).
    readonly property int side: 176
    readonly property int tileRadius: 18

    // Month shown in the calendar tile; arrows move it, closing the popup resets it.
    property int monthOffset: 0
    onVisibleChanged: if (!visible) monthOffset = 0

    // Screen sharing banner
    Rectangle {
        visible: Share.active
        Layout.fillWidth: true
        Layout.preferredHeight: 50
        radius: root.tileRadius
        color: Theme.attentionSurface

        RowLayout {
            anchors { fill: parent; leftMargin: 14; rightMargin: 10 }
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
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: Share.stop() }
            }
        }
    }

    // Row 1: clock + calendar
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        // Clock tile
        Rectangle {
            id: clockTile
            Layout.preferredWidth: root.side
            Layout.fillHeight: true
            radius: root.tileRadius
            color: Theme.surface

            readonly property date yearStart: new Date(clock.date.getFullYear(), 0, 1)
            readonly property int dayOfYear: Math.floor((clock.date - yearStart) / 86400000) + 1
            // ISO 8601 week number.
            readonly property int isoWeek: {
                const d = new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate())
                d.setDate(d.getDate() + 3 - ((d.getDay() + 6) % 7))
                const w1 = new Date(d.getFullYear(), 0, 4)
                return 1 + Math.round(((d - w1) / 86400000 - 3 + ((w1.getDay() + 6) % 7)) / 7)
            }
            // Share of the day gone, for the thin bar at the bottom.
            readonly property real dayDone: (clock.date.getHours() * 60 + clock.date.getMinutes()) / 1440

            ColumnLayout {
                anchors { fill: parent; margins: 16 }
                spacing: 2

                Text {
                    text: Qt.formatDate(clock.date, "dddd")
                    color: Theme.accent
                    font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                }
                Text {
                    text: Qt.formatDateTime(clock.date, "HH:mm")
                    color: Theme.text
                    font { family: Theme.fontNum; pixelSize: Theme.fsDisplay; weight: Font.Medium; letterSpacing: -1 }
                    lineHeight: 1
                    lineHeightMode: Text.ProportionalHeight
                }
                Text {
                    text: Qt.formatDate(clock.date, "d MMMM")
                    color: Theme.textSoft
                    font { family: Theme.font; pixelSize: Theme.fsLabel }
                }

                Item { Layout.fillHeight: true }

                Text {
                    text: "Week " + clockTile.isoWeek + " · day " + clockTile.dayOfYear
                    color: Theme.muted
                    font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.Medium }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    Layout.preferredHeight: 4
                    radius: 2
                    color: Theme.track
                    Rectangle {
                        width: parent.width * clockTile.dayDone
                        height: parent.height
                        radius: 2
                        color: Theme.accent
                    }
                }
            }
        }

        // Calendar tile
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: cal.implicitHeight + 24
            radius: root.tileRadius
            color: Theme.surface

            ColumnLayout {
                id: cal
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12; leftMargin: 14 }
                spacing: 6

                // First day of the month being shown.
                readonly property date shownMonth: new Date(clock.date.getFullYear(), clock.date.getMonth() + root.monthOffset, 1)
                // First cell: the Monday on or before the 1st.
                readonly property date monday: {
                    const d = new Date(shownMonth)
                    d.setDate(d.getDate() - ((d.getDay() + 6) % 7))
                    return d
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        text: Qt.formatDate(cal.shownMonth, "MMMM yyyy")
                        color: Theme.text
                        font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                    }
                    // Back to today, only when another month is shown.
                    Rectangle {
                        visible: root.monthOffset !== 0
                        Layout.preferredHeight: 24
                        Layout.preferredWidth: todayLabel.implicitWidth + 16
                        radius: 12
                        color: todayHover.hovered ? Theme.surface3 : Theme.surface2
                        Text {
                            id: todayLabel
                            anchors.centerIn: parent
                            text: "Today"
                            color: Theme.text
                            font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.DemiBold }
                        }
                        HoverHandler { id: todayHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.monthOffset = 0 }
                    }
                    Repeater {
                        model: [{ icon: "chevron_left", step: -1 }, { icon: "chevron_right", step: 1 }]
                        Rectangle {
                            required property var modelData
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            radius: 12
                            color: navHover.hovered ? Theme.surface3 : "transparent"
                            Icon { anchors.centerIn: parent; name: parent.modelData.icon; font.pixelSize: Theme.fsTitle }
                            HoverHandler { id: navHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: root.monthOffset += parent.modelData.step }
                        }
                    }
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 7
                    columnSpacing: 2
                    rowSpacing: 1

                    Repeater {
                        model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                        Text {
                            required property string modelData
                            required property int index
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.minimumWidth: 0
                            Layout.bottomMargin: 2
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData
                            color: index >= 5 ? Theme.dim : Theme.muted
                            font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.Medium }
                        }
                    }
                    // Always six weeks, so the tile keeps its height between months.
                    Repeater {
                        model: 42
                        Rectangle {
                            required property int index
                            readonly property date day: new Date(cal.monday.getFullYear(), cal.monday.getMonth(), cal.monday.getDate() + index)
                            readonly property bool today: day.toDateString() === clock.date.toDateString()
                            readonly property bool otherMonth: day.getMonth() !== cal.shownMonth.getMonth()
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.minimumWidth: 0
                            Layout.preferredHeight: 22
                            radius: 11
                            color: today ? Theme.accent : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: parent.day.getDate()
                                color: parent.today ? Theme.accentInk
                                     : parent.otherMonth ? Theme.dim
                                     : (parent.index % 7 >= 5 ? Theme.muted : Theme.textSoft)
                                font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: parent.today ? Font.DemiBold : Font.Medium }
                            }
                        }
                    }
                }
            }
        }
    }

    // Row 2: media + notifications
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        // Media tile
        Rectangle {
            id: media
            readonly property var player: Mpris.players.values[0] ?? null
            readonly property real length: player?.lengthSupported ? player.length : 0
            readonly property real position: player?.position ?? 0
            readonly property real progress: length > 0 ? Math.min(1, position / length) : 0

            function fmt(s) {
                s = Math.max(0, Math.floor(s))
                return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
            }

            Layout.fillWidth: true
            Layout.preferredHeight: 104
            radius: root.tileRadius
            color: Theme.surface
            clip: true

            // Position is not pushed by MPRIS; poll it while something plays and the popup is up.
            Timer {
                interval: 1000
                repeat: true
                running: media.visible && (media.player?.isPlaying ?? false)
                onTriggered: media.player.positionChanged()
            }

            // Album art faintly behind the tile.
            Image {
                anchors.fill: parent
                source: art.source
                fillMode: Image.PreserveAspectCrop
                opacity: status === Image.Ready ? 0.14 : 0
                visible: opacity > 0
                sourceSize { width: 64; height: 64 }
                smooth: true
            }

            RowLayout {
                anchors { fill: parent; margins: 12 }
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 80
                    Layout.preferredHeight: 80
                    radius: 12
                    color: Theme.surface3
                    clip: true
                    Icon {
                        anchors.centerIn: parent
                        visible: art.status !== Image.Ready
                        name: "music_note"
                        color: Theme.muted
                        font.pixelSize: 28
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
                    Layout.fillHeight: true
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
                        text: media.player ? (media.player.trackArtist || media.player.identity) : "Start something to see it here"
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsBody }
                    }

                    Item { Layout.fillHeight: true }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        opacity: media.player ? 1 : 0.35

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
                        Text {
                            visible: media.length > 0
                            text: media.fmt(media.position) + " / " + media.fmt(media.length)
                            color: Theme.muted
                            font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.Medium }
                        }

                        Repeater {
                            model: [
                                { icon: "skip_previous", act: "prev" },
                                { icon: "play", act: "toggle" },
                                { icon: "skip_next", act: "next" }
                            ]
                            Rectangle {
                                required property var modelData
                                readonly property bool main: modelData.act === "toggle"
                                readonly property bool can: !media.player ? false
                                    : modelData.act === "prev" ? media.player.canGoPrevious
                                    : modelData.act === "next" ? media.player.canGoNext
                                    : media.player.canTogglePlaying
                                Layout.preferredWidth: 30
                                Layout.preferredHeight: 30
                                radius: 15
                                color: main ? Theme.text : (btnHover.hovered && can ? Theme.surface3 : "transparent")
                                Icon {
                                    anchors.centerIn: parent
                                    name: parent.main ? (media.player?.isPlaying ? "pause" : "play_arrow") : parent.modelData.icon
                                    filled: true
                                    color: parent.main ? Theme.bg : Theme.text
                                    font.pixelSize: parent.main ? Theme.fsTitle : Theme.fsLead + 2
                                }
                                HoverHandler { id: btnHover; cursorShape: parent.can ? Qt.PointingHandCursor : Qt.ArrowCursor }
                                TapHandler {
                                    enabled: parent.can
                                    onTapped: {
                                        const a = parent.modelData.act
                                        if (a === "prev") media.player.previous()
                                        else if (a === "next") media.player.next()
                                        else media.player.togglePlaying()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Notifications tile: count + latest one.
        Rectangle {
            id: latest
            readonly property var all: Notifs.all.values
            readonly property var n: all.length > 0 ? all[all.length - 1] : null

            Layout.preferredWidth: root.side
            Layout.preferredHeight: 104
            radius: root.tileRadius
            color: Theme.surface

            ColumnLayout {
                anchors { fill: parent; margins: 12; leftMargin: 14 }
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Icon {
                        name: Notifs.dnd ? "notifications_off" : "notifications"
                        filled: latest.n !== null
                        color: latest.n ? Theme.accent : Theme.muted
                        font.pixelSize: Theme.fsTitle
                    }
                    Text {
                        Layout.fillWidth: true
                        text: latest.all.length === 0 ? "Notifications" : latest.all.length + (latest.all.length === 1 ? " notification" : " notifications")
                        elide: Text.ElideRight
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.Medium }
                    }
                }

                Item { Layout.fillHeight: true }

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: latest.n ? latest.n.summary : "All caught up"
                    color: latest.n ? Theme.text : Theme.textSoft
                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: latest.n ? latest.n.appName + " · " + Notifs.ago(latest.n, clock.date.getTime())
                                   : (Notifs.dnd ? "Do Not Disturb is on" : "Nothing new")
                    textFormat: Text.PlainText
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fsBody }
                }
            }
        }
    }
}
