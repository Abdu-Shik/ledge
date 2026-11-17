import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts

// Three separate layer surfaces so the space between notches stays click-through.
Scope {
    id: root
    property var screen

    // Reserve the bar height once so tiled windows start below the notches.
    PanelWindow {
        screen: root.screen
        anchors { top: true; left: true; right: true }
        implicitHeight: 1
        exclusiveZone: Theme.barHeight
        color: "transparent"
        mask: Region {}
    }

    // LEFT: workspaces
    PanelWindow {
        screen: root.screen
        anchors { top: true; left: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        implicitWidth: left.implicitWidth
        implicitHeight: left.implicitHeight

        Notch {
            id: left
            side: "left"
            contentWidth: 168
            content: RowLayout {
                anchors.fill: parent
                spacing: 8
                Repeater {
                    model: 5
                    Rectangle {
                        required property int index
                        readonly property var ws: Hyprland.workspaces.values.find(w => w.id === index + 1)
                        readonly property bool active: Hyprland.focusedWorkspace?.id === index + 1
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: active ? 26 : 8
                        implicitHeight: 8
                        radius: 4
                        color: active ? Theme.accent : (ws ? Theme.text : Theme.dim)
                        Behavior on implicitWidth { NumberAnimation { duration: 150 } }
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6
                            onClicked: Hyprland.dispatch(`workspace ${index + 1}`)
                        }
                    }
                }
                Item { Layout.fillWidth: true }
            }
        }
    }

    // CENTER: island
    PanelWindow {
        screen: root.screen
        anchors { top: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        implicitWidth: island.implicitWidth
        implicitHeight: island.implicitHeight

        SystemClock { id: clock; precision: SystemClock.Minutes }

        Notch {
            id: island
            side: "center"
            contentWidth: 200
            content: Text {
                anchors.centerIn: parent
                text: Qt.formatDateTime(clock.date, "HH:mm")
                color: Theme.text
                font { family: Theme.fontNum; pixelSize: 14; weight: Font.DemiBold }
            }
        }
    }

    // RIGHT: status
    PanelWindow {
        screen: root.screen
        anchors { top: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        implicitWidth: right.implicitWidth
        implicitHeight: right.implicitHeight

        Notch {
            id: right
            side: "right"
            contentWidth: 168
            content: Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                text: "wifi  bt  vol  82"
                color: Theme.text
                font { family: Theme.font; pixelSize: 12 }
            }
        }
    }
}
