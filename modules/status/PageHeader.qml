import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config

// Top of a quick-settings page: round back button, title, and a switch if the page has one.
RowLayout {
    id: head
    property string title
    property bool switchable: false
    property bool switchEnabled: true
    property bool on: false
    signal back()
    signal toggled()

    Layout.fillWidth: true
    spacing: 12

    Rectangle {
        Layout.preferredWidth: 44
        Layout.preferredHeight: 44
        radius: 22
        color: backHover.hovered ? Theme.surface3 : Theme.surface
        Icon { anchors.centerIn: parent; name: "chevron_left"; font.pixelSize: 22 }
        HoverHandler { id: backHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: head.back() }
    }
    Text {
        Layout.fillWidth: true
        elide: Text.ElideRight
        text: head.title
        color: Theme.text
        font { family: Theme.fontNum; pixelSize: 17; weight: Font.DemiBold }
    }
    PageSwitch {
        visible: head.switchable
        enabled: head.switchEnabled
        Layout.rightMargin: 14
        on: head.on
        onToggled: head.toggled()
    }
}
