import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// Right edge drawer: notification history (newest first), DND switch, clear all.
// Hover the right screen edge or `qs ipc call popups toggle notifs`; Esc closes.
PanelWindow {
    id: win

    readonly property real drawerWidth: 380
    readonly property real stripWidth: 4
    property bool hovered: false
    // Pinned (keybind / IPC) opens only on the screen under the cursor.
    readonly property bool pinned: Popups.pinned === "notifs" && Popups.pinnedScreen === (screen?.name ?? "")
    readonly property bool shown: hovered || pinned

    // Newest first.
    readonly property var items: [...Notifs.all.values].reverse()

    anchors { top: true; bottom: true; right: true }
    margins { top: Theme.drawerInset - Theme.ear; bottom: Theme.drawerInset - Theme.ear }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    implicitWidth: drawerWidth
    mask: Region { item: shown ? panel : (Theme.edgeOn("right") ? strip : null) }
    WlrLayershell.namespace: "ledge-notifs"
    // OnDemand, not Exclusive: the focus grab below gives it the keyboard while pinned, and an
    // Exclusive layer ends that grab at once.
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    function close() {
        Popups.close()
        hovered = false
    }

    // Pinned: a click outside, or Esc, closes it.
    HyprlandFocusGrab {
        windows: [win]
        active: win.pinned
        onCleared: win.close()
    }

    // Toasts would sit on top of the drawer, so they hide while any drawer is open.
    onShownChanged: Popups.notifDrawers += shown ? 1 : -1
    Component.onDestruction: if (shown) Popups.notifDrawers -= 1

    SystemClock { id: clock; precision: SystemClock.Minutes }

    Item {
        id: strip
        width: win.stripWidth
        y: Theme.ear
        height: parent.height - 2 * Theme.ear
        anchors.right: parent.right
        // Open only after the pointer has rested on the edge, so a passing cursor does not trigger it.
        HoverHandler {
            enabled: Theme.edgeOn("right")
            onHoveredChanged: {
                if (hovered) dwell.restart()
                else dwell.stop()
            }
        }
        Timer { id: dwell; interval: Theme.edgeDwell; onTriggered: { closeTimer.stop(); win.hovered = true } }
    }

    Item {
        id: panel
        height: parent.height
        width: win.drawerWidth
        x: win.shown ? parent.width - width : parent.width
        visible: x < parent.width - 1
        Behavior on x { NumberAnimation { duration: Theme.ms(220); easing.type: Easing.OutCubic } }

        focus: true
        Keys.onEscapePressed: win.close()

        HoverHandler {
            onHoveredChanged: {
                if (hovered) { closeTimer.stop(); win.hovered = true }
                else closeTimer.restart()
            }
        }
        Timer { id: closeTimer; interval: 0; onTriggered: win.hovered = false }

        Rectangle {
            id: body
            anchors { fill: parent; topMargin: Theme.ear; bottomMargin: Theme.ear }
            color: Theme.bg
            topLeftRadius: Theme.drawerRadius
            bottomLeftRadius: Theme.drawerRadius
        }
        // Concave fillets where the drawer meets the screen edge.
        Ear { corner: "bottomRight"; anchors { right: body.right; bottom: body.top } }
        Ear { corner: "topRight"; anchors { right: body.right; top: body.bottom } }

        ColumnLayout {
            anchors { fill: parent; margins: 18; topMargin: 18 + Theme.ear; bottomMargin: 18 + Theme.ear }
            spacing: 12

            // Header
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: "Notifications"
                    color: Theme.text
                    font { family: Theme.fontNum; pixelSize: Theme.fsTitle; weight: Font.DemiBold }
                }
                Item {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: clearLabel.implicitWidth + 20
                    opacity: Notifs.count > 0 ? 1 : 0.4
                    Text {
                        id: clearLabel
                        anchors.centerIn: parent
                        text: "Clear all"
                        color: Theme.accent
                        font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium }
                    }
                    HoverHandler { cursorShape: (Notifs.count > 0) ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    TapHandler { enabled: Notifs.count > 0; onTapped: Notifs.clearAll() }
                }
            }

            // Do not disturb
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                radius: 12
                color: Theme.surface

                RowLayout {
                    anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                    Text {
                        Layout.fillWidth: true
                        text: "Do not disturb"
                        color: Theme.text
                        font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.Medium }
                    }
                    Rectangle {
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 20
                        radius: 10
                        color: Notifs.dnd ? Theme.accent : Theme.dim
                        Behavior on color { ColorAnimation { duration: Theme.ms(120) } }
                        Rectangle {
                            y: 2
                            x: Notifs.dnd ? parent.width - width - 2 : 2
                            width: 16
                            height: 16
                            radius: 8
                            color: Notifs.dnd ? Theme.bg : Theme.textSoft
                            Behavior on x { NumberAnimation { duration: Theme.ms(120) } }
                        }
                    }
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: Notifs.dnd = !Notifs.dnd }
            }

            // History
            Flickable {
                id: scroller
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: cards.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: cards
                    width: scroller.width
                    spacing: 12

                    Repeater {
                        model: win.items

                        Rectangle {
                            id: card
                            required property var modelData
                            readonly property var n: modelData
                            readonly property bool critical: n.urgency === NotificationUrgency.Critical
                            readonly property string shot: Capture.shotPath(n)
                            // The app's actions, plus Edit on our own screenshots.
                            readonly property var buttons: {
                                const out = [...n.actions].map(a => ({ text: a.text, run: () => a.invoke() }))
                                if (shot !== "") out.push({ text: "Edit", run: () => { win.close(); Capture.edit(shot) } })
                                return out
                            }

                            Layout.fillWidth: true
                            Layout.preferredHeight: cardCol.implicitHeight + 24
                            radius: 14
                            color: Theme.surface
                            border.width: critical ? 2 : 0
                            border.color: Theme.attention

                            HoverHandler { id: cardHover }

                            ColumnLayout {
                                id: cardCol
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                                spacing: 4

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: card.n.appName
                                        color: Theme.muted
                                        font { family: Theme.font; pixelSize: Theme.fsBody }
                                    }
                                    Text {
                                        visible: !cardHover.hovered
                                        text: Notifs.ago(card.n, clock.date.getTime())
                                        color: Theme.muted
                                        font { family: Theme.font; pixelSize: Theme.fsCaption }
                                    }
                                    // Dismiss replaces the time while hovering.
                                    Icon {
                                        visible: cardHover.hovered
                                        name: "close"
                                        color: Theme.muted
                                        font.pixelSize: Theme.fsLead
                                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                                        TapHandler { onTapped: card.n.dismiss() }
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: card.n.summary
                                    color: Theme.text
                                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    visible: text !== ""
                                    text: card.n.body
                                    textFormat: Text.StyledText
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 4
                                    elide: Text.ElideRight
                                    color: Theme.textSoft
                                    font { family: Theme.font; pixelSize: Theme.fsBody }
                                }
                                RowLayout {
                                    Layout.topMargin: 4
                                    visible: card.buttons.length > 0
                                    spacing: 8
                                    Repeater {
                                        model: card.buttons
                                        Rectangle {
                                            required property var modelData
                                            Layout.preferredHeight: 26
                                            Layout.preferredWidth: actionLabel.implicitWidth + 22
                                            radius: 13
                                            color: Theme.bg
                                            Text {
                                                id: actionLabel
                                                anchors.centerIn: parent
                                                text: parent.modelData.text
                                                color: Theme.text
                                                font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium }
                                            }
                                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                                            TapHandler { onTapped: parent.modelData.run() }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Centred in the visible area: the list content has no height while it is empty.
                Text {
                    parent: scroller
                    anchors.centerIn: parent
                    visible: win.items.length === 0
                    text: "No notifications"
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fsLabel }
                }
            }
        }
    }
}
