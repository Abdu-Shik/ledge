import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

// Volume / brightness pill, bottom center. Never takes input.
PanelWindow {
    id: win

    anchors { bottom: true }
    margins { bottom: 48 }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    implicitWidth: 260
    implicitHeight: 52
    visible: pill.opacity > 0.01
    mask: Region {}
    WlrLayershell.namespace: "ledge-osd"

    Rectangle {
        id: pill
        anchors.fill: parent
        radius: height / 2
        color: Theme.bg
        opacity: Osd.visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }

        RowLayout {
            anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
            spacing: 12

            Icon { name: Osd.icon; font.pixelSize: Theme.fsHeading }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 6
                radius: 3
                color: Theme.dim
                Rectangle {
                    width: parent.width * (Osd.muted ? 0 : Osd.level)
                    height: parent.height
                    radius: 3
                    color: Osd.muted ? Theme.attention : Theme.accent
                    Behavior on width { NumberAnimation { duration: 80 } }
                }
            }

            Text {
                Layout.preferredWidth: 34
                horizontalAlignment: Text.AlignRight
                text: Osd.muted ? "mute" : Math.round(Osd.level * 100)
                color: Theme.text
                font { family: Theme.fontNum; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
            }
        }
    }
}
