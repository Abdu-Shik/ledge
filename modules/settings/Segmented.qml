import QtQuick
import QtQuick.Layouts
import qs.config

// Segmented choice: `options` are labels, `index` the selected one; `picked(i)` on tap.
Rectangle {
    id: seg

    property var options: []
    property int index: -1
    signal picked(int i)

    implicitWidth: buttons.implicitWidth + 4
    implicitHeight: 32
    radius: 10
    color: Theme.surface2

    Row {
        id: buttons
        anchors.centerIn: parent
        spacing: 2

        Repeater {
            model: seg.options
            Rectangle {
                id: opt
                required property string modelData
                required property int index
                readonly property bool on: index === seg.index
                width: label.implicitWidth + 24
                height: 28
                radius: 8
                color: on ? Theme.track : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.ms(120) } }

                Text {
                    id: label
                    anchors.centerIn: parent
                    text: opt.modelData
                    color: opt.on || optHover.hovered ? Theme.text : Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium }
                }
                HoverHandler { id: optHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: seg.picked(opt.index) }
            }
        }
    }
}
