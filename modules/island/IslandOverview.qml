import Quickshell
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import qs.components
import qs.config
import qs.services

// Overview tab, three columns (688 × 248 inside the 720-wide island):
//   [ clock ][ calendar, four weeks ][ media or quick actions ]
//   [       ][                      ][ notifications          ]
// plus a screen-sharing banner on top while the screen is shared.
ColumnLayout {
    id: root
    width: parent.width
    spacing: 8

    SystemClock { id: clock; precision: SystemClock.Minutes }
    // Its tick timer is monotonic and stalls across suspend: re-read the time on wake.
    Connections { target: Idle; function onResumed() { clock.enabled = false; clock.enabled = true } }

    // Month shown in the calendar, relative to this one; arrows and the wheel move it, closing
    // the popup resets it.
    property int monthOffset: 0
    onVisibleChanged: if (!visible) monthOffset = 0

    readonly property int gap: 8
    readonly property int tilesHeight: 248

    // Screen sharing banner
    Rectangle {
        visible: Share.active
        Layout.fillWidth: true
        Layout.preferredHeight: 50
        radius: 18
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

    RowLayout {
        Layout.fillWidth: true
        Layout.preferredHeight: root.tilesHeight
        spacing: root.gap

        // --- Clock column ------------------------------------------------------------------
        Tile {
            id: clockTile
            Layout.preferredWidth: 150
            Layout.fillHeight: true

            // Share of the day gone.
            readonly property real dayDone: (clock.date.getHours() * 60 + clock.date.getMinutes()) / 1440

            ColumnLayout {
                anchors { fill: parent; margins: 14 }
                spacing: 0

                Text {
                    text: Qt.formatDate(clock.date, "dddd")
                    color: Theme.accent
                    font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                }
                Text {
                    Layout.topMargin: 1
                    text: Qt.formatDate(clock.date, "d MMMM")
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fsBody }
                }

                Item { Layout.fillHeight: true }

                // Hours over minutes, minutes in the accent, lines packed tight (0.92 em).
                Text {
                    text: Qt.formatDateTime(clock.date, "HH") + "<br><font color=\"" + Theme.accent + "\">"
                        + Qt.formatDateTime(clock.date, "mm") + "</font>"
                    textFormat: Text.StyledText
                    color: Theme.text
                    lineHeightMode: Text.FixedHeight
                    lineHeight: 57
                    font { family: Theme.fontNum; pixelSize: 62; weight: Font.Medium; letterSpacing: -2 }
                    font.features: { "tnum": 1 }
                }

                Item { Layout.fillHeight: true }

                // Weather, when it could be fetched and is not turned off in Settings › Island.
                RowLayout {
                    visible: Weather.available && Prefs.island.weather
                    Layout.bottomMargin: 8
                    spacing: 6
                    Icon { name: Weather.icon; font.pixelSize: Theme.fsTitle }
                    Text {
                        text: Weather.temp + "°"
                        color: Theme.text
                        font { family: Theme.fontNum; pixelSize: Theme.fsTitle; weight: Font.DemiBold }
                    }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: Weather.desc
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsCaption }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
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
                Text {
                    Layout.topMargin: 4
                    text: "Day " + Math.round(clockTile.dayDone * 100) + "%"
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fsCaption }
                }
            }
        }

        // --- Calendar ---------------------------------------------------------------------------
        // This month: four weeks starting the week before this one, plus the year footer.
        // Other months: the whole month in six weeks (footer hidden to make room).
        Tile {
            id: calTile
            Layout.preferredWidth: 250
            Layout.fillHeight: true

            readonly property date today: new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate())
            // Month on screen; lags monthOffset while the page-turn animation runs.
            property int shown: root.monthOffset
            readonly property bool home: shown === 0
            readonly property date month: new Date(today.getFullYear(), today.getMonth() + shown, 1)
            readonly property int weeks: home ? 4 : 6
            // First cell: Monday of last week, or the Monday on or before the 1st.
            readonly property date first: {
                const d = new Date(home ? today : month)
                d.setDate(d.getDate() - ((d.getDay() + 6) % 7) - (home ? 7 : 0))
                return d
            }

            // Page turn, after Caelestia's dashboard calendar: fade the old month out while it
            // slides away, then slide the new one in with a slight overshoot (Material 3
            // expressive spatial / effects curves). Vertical, like the wheel: a later month
            // comes up from below, an earlier one down from above.
            readonly property int travel: 24
            property int dir: 1                // +1 later month, -1 earlier; fixed per turn
            property real animY: 0
            property real animOpacity: 1
            clip: true
            NumberAnimation {
                id: slideOut
                target: calTile; property: "animY"
                duration: Theme.ms(350)
                easing { type: Easing.BezierSpline; bezierCurve: [0.42, 1.67, 0.21, 0.90, 1, 1] }
            }
            Behavior on shown {
                SequentialAnimation {
                    ScriptAction {
                        script: {
                            // monthOffset already holds the target; shown is still the old month.
                            calTile.dir = root.monthOffset > calTile.shown ? 1 : -1
                            slideOut.to = -calTile.travel * calTile.dir
                            slideOut.restart()
                        }
                    }
                    NumberAnimation {
                        target: calTile; property: "animOpacity"; to: 0; duration: Theme.ms(150)
                        easing { type: Easing.BezierSpline; bezierCurve: [0.31, 0.94, 0.34, 1.00, 1, 1] }
                    }
                    ScriptAction { script: { slideOut.stop(); calTile.animY = calTile.travel * calTile.dir } }
                    PropertyAction {}
                    ParallelAnimation {
                        NumberAnimation {
                            target: calTile; property: "animY"; to: 0; duration: Theme.ms(500)
                            easing { type: Easing.BezierSpline; bezierCurve: [0.38, 1.21, 0.22, 1.00, 1, 1] }
                        }
                        NumberAnimation {
                            target: calTile; property: "animOpacity"; to: 1; duration: Theme.ms(200)
                            easing { type: Easing.BezierSpline; bezierCurve: [0.34, 0.80, 0.34, 1.00, 1, 1] }
                        }
                    }
                }
            }

            // ISO 8601 week number and day of the year, for the footer.
            readonly property int isoWeek: {
                const d = new Date(today)
                d.setDate(d.getDate() + 3 - ((d.getDay() + 6) % 7))
                const w1 = new Date(d.getFullYear(), 0, 4)
                return 1 + Math.round(((d - w1) / 86400000 - 3 + ((w1.getDay() + 6) % 7)) / 7)
            }
            readonly property int dayOfYear: Math.round((today - new Date(today.getFullYear(), 0, 1)) / 86400000) + 1
            readonly property int daysInYear: new Date(today.getFullYear(), 1, 29).getMonth() === 1 ? 366 : 365

            ColumnLayout {
                anchors { fill: parent; leftMargin: 14; rightMargin: 14; topMargin: 10; bottomMargin: 14 }
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        opacity: calTile.animOpacity
                        transform: Translate { y: calTile.animY }
                        text: Qt.formatDate(calTile.month, "MMMM yyyy")
                        color: Theme.text
                        font { family: Theme.fontNum; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                    }
                    // Back to today, only when another page is shown.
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
                            color: navHover.hovered ? Qt.rgba(1, 1, 1, 0.1) : "transparent"
                            Icon { anchors.centerIn: parent; name: parent.modelData.icon; font.pixelSize: Theme.fsTitle }
                            HoverHandler { id: navHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: root.monthOffset += parent.modelData.step }
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                GridLayout {
                    Layout.fillWidth: true
                    opacity: calTile.animOpacity
                    transform: Translate { y: calTile.animY }
                    columns: 7
                    columnSpacing: 2
                    rowSpacing: 2

                    Repeater {
                        model: ["M", "T", "W", "T", "F", "S", "S"]
                        Text {
                            required property string modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.minimumWidth: 0
                            Layout.bottomMargin: 2
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData
                            color: Theme.muted
                            font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.Medium }
                        }
                    }
                    Repeater {
                        model: 42
                        Rectangle {
                            required property int index
                            visible: index < calTile.weeks * 7
                            readonly property date day: new Date(calTile.first.getFullYear(), calTile.first.getMonth(), calTile.first.getDate() + index)
                            readonly property bool isToday: day.getTime() === calTile.today.getTime()
                            readonly property bool past: day < calTile.today
                            readonly property bool otherMonth: day.getMonth() !== calTile.month.getMonth()
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.minimumWidth: 0
                            Layout.preferredHeight: calTile.home ? 26 : 22
                            radius: 8
                            color: isToday ? Theme.accent : "transparent"
                            // Ring at 20 % of the accent around today.
                            border.width: 0
                            Rectangle {
                                visible: parent.isToday
                                anchors { fill: parent; margins: -3 }
                                radius: 11
                                color: "transparent"
                                border { width: 3; color: Qt.alpha(Theme.accent, 0.2) }
                            }
                            Text {
                                anchors.centerIn: parent
                                text: parent.day.getDate()
                                color: parent.isToday ? Theme.accentInk
                                     : parent.otherMonth ? Theme.dim
                                     : parent.past ? Theme.muted
                                     : Theme.textSoft
                                font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: parent.isToday ? Font.DemiBold : Font.Medium }
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                // Footer: where today sits in the year.
                Rectangle {
                    visible: calTile.home
                    opacity: calTile.animOpacity
                    transform: Translate { y: calTile.animY }
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    radius: 10
                    color: Theme.surface2
                    RowLayout {
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                        spacing: 10
                        Rectangle { Layout.preferredWidth: 3; Layout.preferredHeight: 20; radius: 2; color: Theme.accent }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                text: "Week " + calTile.isoWeek
                                color: Theme.text
                                font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                            }
                            Text {
                                text: "Day " + calTile.dayOfYear + " of " + calTile.daysInYear
                                color: Theme.muted
                                font { family: Theme.font; pixelSize: Theme.fsCaption }
                            }
                        }
                    }
                }
            }

            // Wheel up: previous month, down: next. Touchpads add up to one notch per step.
            // On top, wheel only: clicks and hovers still reach the controls below.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                cursorShape: undefined   // MouseArea sets an arrow cursor by default; unset it so the items below keep theirs
                property real acc: 0
                onWheel: e => {
                    acc += Math.abs(e.angleDelta.x) > Math.abs(e.angleDelta.y) ? e.angleDelta.x : e.angleDelta.y
                    if (acc >= 120) { root.monthOffset -= 1; acc = 0 }
                    else if (acc <= -120) { root.monthOffset += 1; acc = 0 }
                    e.accepted = true
                }
            }
        }

        // --- Right column: media (or quick actions) over notifications ----------------------
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: root.gap

            Tile {
                id: media
                readonly property var player: NotchState.media
                readonly property real length: player?.lengthSupported ? player.length : 0
                readonly property real position: player?.position ?? 0
                readonly property real progress: length > 0 ? Math.min(1, position / length) : 0

                // Tint from the album art's dominant colour, else the accent.
                readonly property color base: {
                    const cs = quant.colors ?? []
                    let best = null, score = -1
                    for (const c of cs) {
                        const s = c.hsvSaturation * c.hsvValue
                        if (s > score) { score = s; best = c }
                    }
                    return best && art.status === Image.Ready ? best : Theme.accent
                }
                readonly property color light: Qt.tint(base, Qt.rgba(1, 1, 1, 0.6))
                readonly property color soft: Qt.tint(Theme.muted, Qt.alpha(base, 0.3))

                function fmt(s) {
                    s = Math.max(0, Math.floor(s))
                    return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
                }

                Layout.fillWidth: true
                Layout.preferredHeight: 132
                clip: true

                ColorQuantizer {
                    id: quant
                    source: art.status === Image.Ready ? art.source : ""
                    depth: 2
                    rescaleSize: 32
                }

                // Position is not pushed by MPRIS; poll it while something plays and the popup is up.
                Timer {
                    interval: 1000
                    repeat: true
                    running: media.visible && media.player !== null && (media.player?.isPlaying ?? false)
                    onTriggered: media.player.positionChanged()
                }

                // Playing: radial tint from the top-left corner.
                Shape {
                    anchors.fill: parent
                    visible: media.player !== null
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: -1
                        fillGradient: RadialGradient {
                            centerX: 0; centerY: 0; focalX: 0; focalY: 0
                            centerRadius: media.width * 1.3
                            GradientStop { position: 0; color: Qt.tint(Theme.surface, Qt.alpha(media.base, 0.38)) }
                            GradientStop { position: 0.55; color: Qt.tint(Theme.surface, Qt.alpha(media.base, 0.08)) }
                            GradientStop { position: 1; color: Theme.surface }
                        }
                        PathRectangle { width: media.width; height: media.height; radius: media.radius }
                    }
                }

                // Faint spectrum along the bottom, only while there is sound.
                Row {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 12; rightMargin: 12 }
                    height: 40
                    spacing: 3
                    opacity: media.player !== null && Cava.playing ? 0.14 : 0
                    visible: opacity > 0.005
                    Behavior on opacity { NumberAnimation { duration: Theme.ms(250) } }
                    Repeater {
                        model: Cava.bars
                        Rectangle {
                            required property int index
                            anchors.bottom: parent.bottom
                            width: (parent.width - (Cava.bars - 1) * 3) / Cava.bars
                            height: 3 + (Cava.values[index] ?? 0) * 37
                            topLeftRadius: 2
                            topRightRadius: 2
                            color: media.light
                            Behavior on height { NumberAnimation { duration: Theme.ms(60) } }
                        }
                    }
                }

                ColumnLayout {
                    visible: media.player !== null
                    anchors { fill: parent; margins: 12 }
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Item {
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 44
                            Rectangle {
                                id: artBox
                                anchors.fill: parent
                                radius: 10
                                color: Theme.surface3
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    shadowEnabled: true
                                    shadowColor: Qt.alpha(media.base, 0.45)
                                    shadowBlur: 0.7
                                    shadowVerticalOffset: 4
                                }
                                Icon {
                                    anchors.centerIn: parent
                                    visible: art.status !== Image.Ready
                                    name: "music_note"
                                    color: Theme.muted
                                    font.pixelSize: Theme.fsHeading
                                }
                                Image {
                                    id: art
                                    anchors.fill: parent
                                    source: media.player?.trackArtUrl ?? ""
                                    sourceSize { width: 88; height: 88 }
                                    fillMode: Image.PreserveAspectCrop
                                    visible: false
                                }
                                MultiEffect {
                                    anchors.fill: parent
                                    visible: art.status === Image.Ready
                                    source: art
                                    maskEnabled: true
                                    maskSource: artMask
                                }
                                Rectangle {
                                    id: artMask
                                    anchors.fill: parent
                                    radius: 10
                                    visible: false
                                    layer.enabled: true
                                }
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: media.player?.trackTitle || "Unknown track"
                                textFormat: Text.PlainText
                                color: Theme.text
                                font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                            }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: media.player?.trackArtist || media.player?.identity || ""
                                textFormat: Text.PlainText
                                color: media.soft
                                font { family: Theme.font; pixelSize: Theme.fsBody }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        opacity: media.length > 0 ? 1 : 0.4
                        Text {
                            text: media.fmt(media.position)
                            color: media.soft
                            font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.Medium }
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 4
                            radius: 2
                            color: Qt.rgba(1, 1, 1, 0.16)
                            Rectangle {
                                width: parent.width * media.progress
                                height: parent.height
                                radius: 2
                                color: media.light
                            }
                        }
                        Text {
                            text: media.length > 0 ? media.fmt(media.length) : "–:––"
                            color: media.soft
                            font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.Medium }
                        }
                    }

                    Row {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 12
                        Repeater {
                            model: [
                                { icon: "skip_previous", act: "prev" },
                                { icon: "play_arrow", act: "toggle" },
                                { icon: "skip_next", act: "next" }
                            ]
                            Rectangle {
                                required property var modelData
                                readonly property bool main: modelData.act === "toggle"
                                readonly property bool can: !media.player ? false
                                    : modelData.act === "prev" ? media.player.canGoPrevious
                                    : modelData.act === "next" ? media.player.canGoNext
                                    : media.player.canTogglePlaying
                                anchors.verticalCenter: parent.verticalCenter
                                width: main ? 34 : 30
                                height: width
                                radius: width / 2
                                color: main ? (btnHover.hovered ? Theme.textSoft : Theme.text)
                                     : (btnHover.hovered && can ? Qt.rgba(1, 1, 1, 0.1) : "transparent")
                                opacity: can ? 1 : 0.4
                                Icon {
                                    anchors.centerIn: parent
                                    name: parent.main ? (media.player?.isPlaying ? "pause" : "play_arrow") : parent.modelData.icon
                                    filled: true
                                    color: parent.main ? Theme.bg : Theme.text
                                    font.pixelSize: parent.main ? Theme.fsTitle + 2 : Theme.fsTitle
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

                // Nothing playing: quick actions instead.
                ColumnLayout {
                    visible: media.player === null
                    anchors { fill: parent; margins: 12 }
                    spacing: 8
                    Text {
                        Layout.preferredHeight: 16
                        text: "Nothing playing"
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.DemiBold }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Repeater {
                            model: [
                                { label: "Screenshot", icon: "screenshot_region", act: "shot" },
                                { label: Capture.recording ? "Stop" : "Record", icon: Capture.recording ? "stop_circle" : "radio_button_checked", act: "rec" },
                                { label: "DND", icon: Notifs.dnd ? "notifications_off" : "notifications", act: "dnd" }
                            ]
                            Rectangle {
                                required property var modelData
                                readonly property bool lit: modelData.act === "dnd" && Notifs.dnd
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.preferredHeight: 72
                                radius: 12
                                color: lit ? Qt.alpha(Theme.accent, 0.18) : (qaHover.hovered ? Theme.surface3 : Theme.surface2)
                                Behavior on color { ColorAnimation { duration: Theme.ms(120) } }
                                Column {
                                    anchors.centerIn: parent
                                    spacing: 7
                                    Icon {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        name: parent.parent.modelData.icon
                                        filled: parent.parent.lit
                                        color: parent.parent.lit ? Theme.accent : Theme.text
                                        font.pixelSize: Theme.fsIcon
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: parent.parent.modelData.label
                                        color: Theme.text
                                        font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.Medium }
                                    }
                                }
                                HoverHandler { id: qaHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler {
                                    onTapped: {
                                        const a = parent.modelData.act
                                        if (a === "dnd") { Notifs.dnd = !Notifs.dnd; return }
                                        Popups.close()
                                        if (a === "shot") Capture.screenshot("region")
                                        else Capture.toggleRecording("screen")
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Notifications: count, the two newest, and a way into the drawer.
            Tile {
                id: notifTile
                readonly property var all: Notifs.all.values
                readonly property var latest: Array.from(all).slice(-2).reverse()

                Layout.fillWidth: true
                Layout.fillHeight: true

                ColumnLayout {
                    anchors { fill: parent; leftMargin: 12; rightMargin: 12; topMargin: 12; bottomMargin: 8 }
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 24
                        spacing: 6
                        Text {
                            text: "Notifications"
                            color: Theme.muted
                            font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.DemiBold }
                        }
                        Rectangle {
                            visible: notifTile.all.length > 0
                            Layout.preferredHeight: 17
                            Layout.preferredWidth: Math.max(17, countLabel.implicitWidth + 12)
                            radius: 8
                            color: Theme.surface3
                            Text {
                                id: countLabel
                                anchors.centerIn: parent
                                text: notifTile.all.length
                                color: Theme.text
                                font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.DemiBold }
                            }
                        }
                        Item { Layout.fillWidth: true }
                        Rectangle {
                            Layout.preferredHeight: 24
                            Layout.preferredWidth: drawerLabel.implicitWidth + 16
                            radius: 8
                            color: drawerHover.hovered ? Theme.surface2 : "transparent"
                            Text {
                                id: drawerLabel
                                anchors.centerIn: parent
                                text: "Open drawer"
                                color: Theme.accent
                                font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.Medium }
                            }
                            HoverHandler { id: drawerHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: Popups.pinned = "notifs" }
                        }
                    }

                    Text {
                        visible: notifTile.all.length === 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        verticalAlignment: Text.AlignVCenter
                        text: Notifs.dnd ? "All caught up · Do Not Disturb is on" : "All caught up"
                        elide: Text.ElideRight
                        color: Theme.textSoft
                        font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium }
                    }

                    Repeater {
                        model: notifTile.latest
                        Item {
                            id: row
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 30
                            HoverHandler { id: rowHover }
                            RowLayout {
                                anchors.fill: parent
                                spacing: 8
                                Rectangle {
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    radius: 7
                                    color: Theme.surface3
                                    Text {
                                        anchors.centerIn: parent
                                        text: {
                                            const a = (row.modelData.appName || "?").replace(/[^A-Za-z0-9]/g, "") || row.modelData.appName || "?"
                                            return a.charAt(0).toUpperCase() + a.charAt(1).toLowerCase()
                                        }
                                        color: Theme.accent
                                        font { family: Theme.fontNum; pixelSize: 10; weight: Font.DemiBold }
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: row.modelData.summary || row.modelData.appName
                                    textFormat: Text.PlainText
                                    color: Theme.text
                                    font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                                }
                                Item {
                                    Layout.preferredWidth: Math.max(22, ago.implicitWidth)
                                    Layout.preferredHeight: 22
                                    Text {
                                        id: ago
                                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                        visible: !rowHover.hovered
                                        text: Notifs.ago(row.modelData, clock.date.getTime())
                                        color: Theme.muted
                                        font { family: Theme.font; pixelSize: Theme.fsCaption }
                                    }
                                    // Dismiss, on hover.
                                    Rectangle {
                                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                        visible: rowHover.hovered
                                        width: 22; height: 22; radius: 11
                                        color: xHover.hovered ? Theme.dim : Theme.surface3
                                        Icon { anchors.centerIn: parent; name: "close"; font.pixelSize: Theme.fsLead }
                                        HoverHandler { id: xHover; cursorShape: Qt.PointingHandCursor }
                                        TapHandler { onTapped: row.modelData.dismiss() }
                                    }
                                }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true; visible: notifTile.all.length > 0 }
                }
            }
        }
    }
}
