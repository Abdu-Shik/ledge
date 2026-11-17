import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Layouts

// Right edge drawer: notification history grouped by app, DND toggle, clear all.
// Hover the right screen edge or `qs ipc call popups toggle notifs`; Esc closes.
PanelWindow {
    id: win

    readonly property real drawerWidth: 380
    readonly property real stripWidth: 4
    property bool hovered: false
    readonly property bool pinned: Popups.pinned === "notifs"
    readonly property bool shown: hovered || pinned

    // Notifications grouped by app name, newest group first.
    readonly property var groups: {
        const order = []
        const map = {}
        for (const n of Notifs.all.values) {
            const key = n.appName || "Unknown"
            if (!map[key]) { map[key] = []; order.push(key) }
            map[key].unshift(n)
        }
        return order.reverse().map(k => ({ app: k, items: map[k] }))
    }

    anchors { top: true; bottom: true; right: true }
    margins { top: Theme.drawerInset - Theme.ear; bottom: Theme.drawerInset - Theme.ear }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    implicitWidth: drawerWidth
    mask: Region { item: shown ? panel : strip }
    WlrLayershell.namespace: "myde-notifs"
    WlrLayershell.keyboardFocus: pinned ? WlrKeyboardFocus.Exclusive
        : (shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None)

    function close() {
        Popups.close()
        hovered = false
    }

    // Toasts would sit on top of the drawer, so they hide while any drawer is open.
    onShownChanged: Popups.notifDrawers += shown ? 1 : -1
    Component.onDestruction: if (shown) Popups.notifDrawers -= 1

    Item {
        id: strip
        width: win.stripWidth
        y: Theme.ear
        height: parent.height - 2 * Theme.ear
        anchors.right: parent.right
        HoverHandler { onHoveredChanged: if (hovered) { closeTimer.stop(); win.hovered = true } }
    }

    Item {
        id: panel
        height: parent.height
        width: win.drawerWidth
        x: win.shown ? parent.width - width : parent.width
        visible: x < parent.width - 1
        Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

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

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "Notifications"
                    color: Theme.text
                    font { family: Theme.font; pixelSize: 16; weight: Font.DemiBold }
                }

                // Do not disturb
                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: dndRow.implicitWidth + 20
                    radius: 15
                    color: Notifs.dnd ? Theme.accent : Theme.surface
                    RowLayout {
                        id: dndRow
                        anchors.centerIn: parent
                        spacing: 4
                        Icon {
                            name: Notifs.dnd ? "notifications_off" : "notifications"
                            color: Notifs.dnd ? Theme.bg : Theme.text
                            font.pixelSize: 16
                        }
                        Text {
                            text: "DND"
                            color: Notifs.dnd ? Theme.bg : Theme.text
                            font { family: Theme.font; pixelSize: 12; weight: Font.Medium }
                        }
                    }
                    TapHandler { onTapped: Notifs.dnd = !Notifs.dnd }
                }

                // Clear all
                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: clearLabel.implicitWidth + 20
                    radius: 15
                    color: Theme.surface
                    opacity: Notifs.count > 0 ? 1 : 0.4
                    Text {
                        id: clearLabel
                        anchors.centerIn: parent
                        text: "Clear"
                        color: Theme.text
                        font { family: Theme.font; pixelSize: 12; weight: Font.Medium }
                    }
                    TapHandler { onTapped: Notifs.clearAll() }
                }
            }

            Flickable {
                id: scroller
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: groupsColumn.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: groupsColumn
                    width: scroller.width
                    spacing: 14

                    Repeater {
                        model: win.groups

                        ColumnLayout {
                            id: group
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    Layout.fillWidth: true
                                    text: group.modelData.app + "  ·  " + group.modelData.items.length
                                    elide: Text.ElideRight
                                    color: Theme.muted
                                    font { family: Theme.font; pixelSize: 11; weight: Font.Medium }
                                }
                                Icon {
                                    name: "close"
                                    color: Theme.muted
                                    font.pixelSize: 15
                                    TapHandler {
                                        onTapped: group.modelData.items.forEach(n => n.dismiss())
                                    }
                                }
                            }

                            Repeater {
                                model: group.modelData.items

                                Rectangle {
                                    id: card
                                    required property var modelData
                                    readonly property var n: modelData
                                    readonly property bool critical: n.urgency === NotificationUrgency.Critical
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: cardContent.implicitHeight + 24
                                    radius: 16
                                    color: Theme.surface
                                    border.width: critical ? 2 : 0
                                    border.color: Theme.attention

                                    RowLayout {
                                        id: cardContent
                                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                                        spacing: 10

                                        Rectangle {
                                            Layout.alignment: Qt.AlignTop
                                            Layout.preferredWidth: 34
                                            Layout.preferredHeight: 34
                                            radius: 9
                                            color: Theme.bg
                                            clip: true
                                            Image {
                                                anchors.fill: parent
                                                fillMode: Image.PreserveAspectCrop
                                                source: card.n.image !== "" ? card.n.image
                                                      : (card.n.appIcon !== "" ? Quickshell.iconPath(card.n.appIcon, true) : "")
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2

                                            RowLayout {
                                                Layout.fillWidth: true
                                                Text {
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                    text: card.n.summary
                                                    color: Theme.text
                                                    font { family: Theme.font; pixelSize: 13; weight: Font.DemiBold }
                                                }
                                                Icon {
                                                    name: "close"
                                                    color: Theme.muted
                                                    font.pixelSize: 15
                                                    TapHandler { onTapped: card.n.dismiss() }
                                                }
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                visible: text !== ""
                                                text: card.n.body
                                                textFormat: Text.StyledText
                                                wrapMode: Text.Wrap
                                                maximumLineCount: 4
                                                elide: Text.ElideRight
                                                color: "#d5d9de"
                                                font { family: Theme.font; pixelSize: 12 }
                                            }
                                            RowLayout {
                                                Layout.topMargin: 4
                                                visible: card.n.actions.length > 0
                                                spacing: 8
                                                Repeater {
                                                    model: card.n.actions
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
                                                            font { family: Theme.font; pixelSize: 12; weight: Font.Medium }
                                                        }
                                                        TapHandler { onTapped: parent.modelData.invoke() }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: win.groups.length === 0
                    text: "No notifications"
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: 13 }
                }
            }
        }
    }
}
