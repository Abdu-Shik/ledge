import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import qs.components
import qs.config
import qs.services

// Notification popups, stacked under the top-right corner, newest on top (see the design's
// "Notification toasts" board). At most four show at once; the rest collapse into a count.
PanelWindow {
    id: win

    anchors { top: true; right: true }
    margins { top: Math.max(Theme.barHeight, Popups.rightExtent) + 12; right: 12 }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: Popups.notifDrawers <= 0
    implicitWidth: 380
    implicitHeight: Math.max(1, stack.implicitHeight)
    mask: Region { item: stack }
    WlrLayershell.namespace: "ledge-toasts"

    // Id of the notification being replied to, -1 = none. Toasts take the keyboard only then.
    property int replyId: -1
    WlrLayershell.keyboardFocus: replyId >= 0 ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    HyprlandFocusGrab {
        windows: [win]
        active: win.replyId >= 0 && win.visible
        onCleared: win.replyId = -1
    }

    // Settings › Notifications › Visible at once
    readonly property int maxVisible: Prefs.notifications.maxToasts

    SystemClock { id: clock; precision: SystemClock.Minutes }

    // Ids of the toasts that are still on their way out (not timed out or dismissed).
    property var live: ({})
    readonly property int liveCount: Object.keys(live).length
    readonly property int overflow: Math.max(0, liveCount - maxVisible)
    function setLive(id, on) {
        const l = Object.assign({}, live)
        if (on) l[id] = true; else delete l[id]
        live = l
    }
    // How many live toasts are newer than this one: below maxVisible = it is shown.
    function rankOf(id) { return Object.keys(live).filter(k => Number(k) > id).length }

    GridLayout {
        id: stack
        width: parent.width
        columns: 1
        rowSpacing: 10
        columnSpacing: 0

        Repeater {
            model: Notifs.all

            Rectangle {
                id: toast
                required property int index
                required property var modelData
                readonly property var n: modelData
                readonly property bool critical: n.urgency === NotificationUrgency.Critical

                // Decided once, when the notification arrives. Notifications kept across a shell
                // reload were already toasted, so they stay in the drawer only.
                // Assigned in onCompleted, not bound: a binding would re-run on every later
                // notification or when quiet ends, and pop old toasts up again.
                property bool shown: false
                readonly property bool onScreen: shown && (replying || win.rankOf(n.id) < win.maxVisible)
                readonly property bool replying: win.replyId === n.id
                property real progress: 1       // time left, 1 → 0

                // Layout kinds
                readonly property bool compact: n.appName === "Recorder" && n.summary === "Recording started"
                // A picture on disk (screenshots) gets the big preview layout. The server turns an
                // icon path into "image://icon//path", so unwrap that.
                readonly property string picPath: (n?.image ?? "").startsWith("image://icon//") ? n.image.slice(13)
                    : ((n?.appIcon ?? "").startsWith("/") ? n.appIcon : "")
                readonly property bool preview: picPath !== ""
                readonly property var buttons: {
                    const out = []
                    const a = n?.actions
                    if (a) for (let i = 0; i < a.length; i++) if (a[i].text !== "") out.push(a[i])
                    if ((n?.hasInlineReply ?? false) && !replying) out.push({ text: "Reply", invoke: () => win.replyId = n.id })
                    return out
                }

                // Sending comes last: it usually closes the notification, which destroys this toast.
                function reply(text) {
                    const target = n
                    win.replyId = -1
                    shown = false
                    target.sendInlineReply(text)
                }

                Component.onCompleted: {
                    shown = Notifs.isNew(n) && (!Notifs.quiet || critical)
                    win.setLive(n.id, shown)
                }
                onShownChanged: win.setLive(n.id, shown)
                Component.onDestruction: { win.setLive(n.id, false); if (replying) win.replyId = -1 }

                visible: onScreen
                Layout.fillWidth: true
                Layout.row: Notifs.all.values.length - 1 - index          // newest on top
                Layout.column: 0
                Layout.preferredHeight: onScreen ? body.implicitHeight + (compact || critical ? 28 : 36) : 0
                radius: compact ? height / 2 : 20
                color: Theme.bg

                HoverHandler { id: hover }

                // Normal toasts hide after the app's timeout, else the one from Settings › Notifications;
                // hovering pauses it unless that is turned off there. Critical ones stay.
                NumberAnimation {
                    target: toast
                    property: "progress"
                    from: 1; to: 0
                    duration: toast.n.expireTimeout > 0 ? toast.n.expireTimeout * 1000 : Prefs.notifications.toastTimeout
                    running: toast.onScreen && !toast.critical
                    paused: toast.replying || (hover.hovered && Prefs.notifications.pauseOnHover)
                    onFinished: toast.shown = false
                }

                Item {
                    id: body
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14; topMargin: toast.compact || toast.critical ? 14 : 14 }
                    implicitHeight: toast.compact ? compactRow.implicitHeight
                        : toast.preview ? previewCol.implicitHeight : standardRow.implicitHeight

                    // Recording started: one line with a Stop button.
                    RowLayout {
                        id: compactRow
                        visible: toast.compact
                        width: parent.width
                        spacing: 12
                        Rectangle { Layout.leftMargin: 2; Layout.preferredWidth: 10; Layout.preferredHeight: 10; radius: 5; color: Theme.attention }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text { text: toast.n.summary; color: Theme.text; font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold } }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: toast.n.body
                                color: Theme.muted
                                font { family: Theme.font; pixelSize: Theme.fsBody }
                            }
                        }
                        Rectangle {
                            visible: Capture.recording
                            Layout.preferredHeight: 30
                            Layout.preferredWidth: stopLabel.implicitWidth + 28
                            radius: 15
                            color: Theme.attentionSurface
                            Text {
                                id: stopLabel
                                anchors.centerIn: parent
                                text: "Stop"
                                color: Theme.attentionText
                                font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                            }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: Capture.stopRecording() }
                        }
                    }

                    // Screenshot-style: preview picture, then text.
                    ColumnLayout {
                        id: previewCol
                        visible: toast.preview
                        width: parent.width
                        spacing: 10
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 128
                            Item {
                                id: previewMask
                                anchors.fill: parent
                                layer.enabled: true
                                visible: false
                                Rectangle { anchors.fill: parent; radius: 12 }
                            }
                            Image {
                                anchors.fill: parent
                                source: toast.preview ? "file://" + toast.picPath : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                sourceSize: Qt.size(700, 260)
                                layer.enabled: true
                                layer.effect: MultiEffect { maskEnabled: true; maskSource: previewMask }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 2
                            spacing: 10
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: toast.n.summary
                                    color: Theme.text
                                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideMiddle
                                    text: toast.n.body
                                    textFormat: Text.PlainText
                                    color: Theme.muted
                                    font { family: Theme.font; pixelSize: Theme.fsBody }
                                }
                            }
                            Repeater {
                                model: toast.buttons.slice(0, 1)
                                Rectangle {
                                    required property var modelData
                                    Layout.preferredHeight: 30
                                    Layout.preferredWidth: pLabel.implicitWidth + 28
                                    radius: 15
                                    color: pHover.hovered ? Theme.surface3 : Theme.surface
                                    Text { id: pLabel; anchors.centerIn: parent; text: parent.modelData.text; color: Theme.text; font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium } }
                                    HoverHandler { id: pHover; cursorShape: Qt.PointingHandCursor }
                                    TapHandler { onTapped: parent.modelData.invoke() }
                                }
                            }
                            // Our own screenshots: annotate. The notification stays in the drawer.
                            Rectangle {
                                readonly property string shot: Capture.shotPath(toast.n)
                                visible: shot !== ""
                                Layout.preferredHeight: 30
                                Layout.preferredWidth: eLabel.implicitWidth + 28
                                radius: 15
                                color: eHover.hovered ? Theme.surface3 : Theme.surface
                                Text { id: eLabel; anchors.centerIn: parent; text: "Edit"; color: Theme.text; font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium } }
                                HoverHandler { id: eHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: { Capture.edit(parent.shot); toast.shown = false } }
                            }
                            CloseButton { onTapped: toast.n.dismiss() }
                        }
                        ReplyField {
                            Layout.fillWidth: true
                            n: toast.n
                            open: toast.replying
                            onClosed: win.replyId = -1
                            onSent: text => toast.reply(text)
                        }
                    }

                    // Everything else: icon tile + text + actions.
                    RowLayout {
                        id: standardRow
                        visible: !toast.compact && !toast.preview
                        width: parent.width
                        spacing: 12

                        Rectangle {
                            Layout.alignment: Qt.AlignTop
                            Layout.preferredWidth: 40
                            Layout.preferredHeight: 40
                            radius: 12
                            color: toast.critical ? Theme.attentionSurface : Theme.surface
                            clip: true
                            readonly property string src: toast.n.image !== "" ? toast.n.image
                                : (toast.n.appIcon !== "" ? Quickshell.iconPath(toast.n.appIcon, true) : "")
                            Image {
                                id: appImg
                                anchors.fill: parent
                                fillMode: Image.PreserveAspectCrop
                                source: parent.src
                                asynchronous: true
                            }
                            // No icon (or it failed to load): a glyph, never an empty square.
                            Icon {
                                anchors.centerIn: parent
                                visible: appImg.status !== Image.Ready
                                name: toast.critical ? "warning" : "notifications"
                                color: toast.critical ? Theme.attention : Theme.accent
                                font.pixelSize: Theme.fsIcon
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: -2
                                spacing: 8
                                Text {
                                    text: toast.n.appName + " · " + Notifs.ago(toast.n, clock.date.getTime())
                                    color: Theme.muted
                                    font { family: Theme.font; pixelSize: Theme.fsCaption }
                                }
                                Rectangle {
                                    visible: toast.critical
                                    Layout.preferredHeight: 18
                                    Layout.preferredWidth: stays.implicitWidth + 16
                                    radius: 9
                                    color: Theme.attentionSurface
                                    Text {
                                        id: stays
                                        anchors.centerIn: parent
                                        text: "STAYS UNTIL DISMISSED"
                                        color: Theme.attentionText
                                        font { family: Theme.font; pixelSize: 10; weight: Font.DemiBold; letterSpacing: 0.6 }
                                    }
                                }
                                Item { Layout.fillWidth: true }
                                CloseButton { onTapped: toast.n.dismiss() }
                            }
                            Text {
                                Layout.fillWidth: true
                                Layout.topMargin: -4
                                elide: Text.ElideRight
                                text: toast.n.summary
                                color: toast.critical ? Theme.attentionText : Theme.text
                                font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: text !== ""
                                text: toast.n.body
                                textFormat: Text.StyledText
                                wrapMode: Text.Wrap
                                maximumLineCount: 3
                                elide: Text.ElideRight
                                color: Theme.textSoft
                                font { family: Theme.font; pixelSize: Theme.fsBody }
                                lineHeight: 1.15
                            }
                            RowLayout {
                                Layout.topMargin: 6
                                visible: toast.buttons.length > 0
                                spacing: 8
                                Repeater {
                                    model: toast.buttons
                                    Rectangle {
                                        required property int index
                                        required property var modelData
                                        Layout.preferredHeight: 30
                                        Layout.preferredWidth: aLabel.implicitWidth + 28
                                        radius: 15
                                        color: index === 0 ? Theme.accent : (aHover.hovered ? Theme.surface3 : Theme.surface)
                                        Text {
                                            id: aLabel
                                            anchors.centerIn: parent
                                            text: parent.modelData.text
                                            color: parent.index === 0 ? Theme.accentInk : Theme.text
                                            font { family: Theme.font; pixelSize: Theme.fsBody; weight: parent.index === 0 ? Font.DemiBold : Font.Medium }
                                        }
                                        HoverHandler { id: aHover; cursorShape: Qt.PointingHandCursor }
                                        TapHandler { onTapped: parent.modelData.invoke() }
                                    }
                                }
                            }
                            ReplyField {
                                Layout.fillWidth: true
                                Layout.topMargin: 6
                                n: toast.n
                                open: toast.replying
                                onClosed: win.replyId = -1
                                onSent: text => toast.reply(text)
                            }
                        }
                    }
                }

                // Time left (normal toasts only).
                Rectangle {
                    visible: !toast.critical && !toast.compact
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14; bottomMargin: 8 }
                    height: 3
                    radius: 1.5
                    color: Theme.surface2
                    Rectangle {
                        width: parent.width * toast.progress
                        height: parent.height
                        radius: parent.radius
                        color: Theme.accent
                        opacity: 0.8
                    }
                }
            }
        }

        // Overflow: the rest are in the drawer.
        Rectangle {
            visible: win.overflow > 0
            Layout.row: 1000
            Layout.column: 0
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredHeight: 32
            Layout.preferredWidth: moreRow.implicitWidth + 32
            radius: 16
            color: Theme.bg
            Row {
                id: moreRow
                anchors.centerIn: parent
                spacing: 8
                Text { text: "+" + win.overflow; color: Theme.accent; font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.DemiBold } }
                Text { text: "more in the notification drawer"; color: Theme.text; font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium } }
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: Popups.toggle("notifs") }
        }
    }
}
