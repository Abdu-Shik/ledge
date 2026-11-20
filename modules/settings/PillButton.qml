import QtQuick
import qs.config

// Small rounded text button for a SettingRow ("Choose…", "Change…").
Rectangle {
    id: pill

    property string text
    signal activated()

    implicitWidth: label.implicitWidth + 28
    implicitHeight: 30
    radius: 15
    color: pillHover.hovered ? Qt.lighter(Theme.surface3, 1.2) : Theme.surface3

    Text {
        id: label
        anchors.centerIn: parent
        text: pill.text
        color: Theme.text
        font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium }
    }
    HoverHandler { id: pillHover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: pill.activated() }
}
