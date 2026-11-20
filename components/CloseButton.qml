import QtQuick
import QtQuick.Layouts
import qs.config

// Small round close button for toasts.
Rectangle {
    signal tapped()

    Layout.preferredWidth: 24
    Layout.preferredHeight: 24
    radius: 12
    color: closeHover.hovered ? Theme.surface : "transparent"
    Icon {
        anchors.centerIn: parent
        name: "close"
        color: closeHover.hovered ? Theme.text : Theme.muted
        font.pixelSize: Theme.fsLead
    }
    HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: parent.tapped() }
}
