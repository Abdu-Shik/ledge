import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// Last row of a list page: opens Settings on `page`.
Rectangle {
    id: more
    property string label
    property string page

    Layout.fillWidth: true
    implicitHeight: 48
    radius: 16
    color: hover.hovered ? Theme.surface2 : Theme.surface
    Text {
        anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
        text: more.label
        color: Theme.textSoft
        font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.Medium }
    }
    Icon {
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        name: "chevron_right"
        color: Theme.muted
        font.pixelSize: 20
    }
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler {
        gesturePolicy: TapHandler.WithinBounds
        onTapped: {
            Popups.detail = ""
            // toggleSettings closes the window when it already shows that page.
            if (Popups.pinned !== "settings" || Popups.settingsPage !== more.page) Popups.toggleSettings(more.page)
        }
    }
}
