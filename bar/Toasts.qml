import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Layouts

// Notification popups, stacked under the top-right corner.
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

    ColumnLayout {
        id: stack
        width: parent.width
        spacing: 10

        Repeater {
            model: Notifs.all

            Rectangle {
                id: toast
                required property var modelData
                readonly property var n: modelData
                readonly property bool critical: n.urgency === NotificationUrgency.Critical
                // Decided once, when the notification arrives.
                property bool shown: !Notifs.quiet || critical

                visible: shown
                Layout.fillWidth: true
                Layout.preferredHeight: shown ? content.implicitHeight + 28 : 0
                radius: 20
                color: Theme.bg
                border.width: critical ? 2 : 0
                border.color: Theme.attention

                // Auto-hide; hovering pauses it. Critical notifications stay until dismissed.
                Timer {
                    interval: toast.n.expireTimeout > 0 ? toast.n.expireTimeout * 1000 : 6000
                    running: toast.shown && !toast.critical && !hover.hovered
                    onTriggered: toast.shown = false
                }

                HoverHandler { id: hover }

                RowLayout {
                    id: content
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                    spacing: 12

                    Rectangle {
                        Layout.alignment: Qt.AlignTop
                        Layout.preferredWidth: 40
                        Layout.preferredHeight: 40
                        radius: 10
                        color: Theme.surface
                        clip: true
                        Image {
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectCrop
                            source: toast.n.image !== "" ? toast.n.image
                                  : (toast.n.appIcon !== "" ? Quickshell.iconPath(toast.n.appIcon, true) : "")
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: toast.n.appName
                                color: Theme.muted
                                font { family: Theme.font; pixelSize: Theme.fsCaption }
                            }
                            Icon {
                                name: "close"
                                color: Theme.muted
                                font.pixelSize: Theme.fsTitle
                                TapHandler { onTapped: toast.n.dismiss() }
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: toast.n.summary
                            color: Theme.text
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
                        }
                        RowLayout {
                            Layout.topMargin: 4
                            visible: toast.n.actions.length > 0
                            spacing: 8
                            Repeater {
                                model: toast.n.actions
                                Rectangle {
                                    required property var modelData
                                    Layout.preferredHeight: 28
                                    Layout.preferredWidth: label.implicitWidth + 24
                                    radius: 14
                                    color: Theme.surface
                                    Text {
                                        id: label
                                        anchors.centerIn: parent
                                        text: parent.modelData.text
                                        color: Theme.text
                                        font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium }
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
