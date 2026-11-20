import QtQuick
import QtQuick.Layouts
import qs.config

// Lock screen card: rounded surface with a padded column for its children.
Rectangle {
    default property alias content: col.data
    property alias spacing: col.spacing

    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + 44
    radius: 24
    color: Theme.surface

    ColumnLayout {
        id: col
        // Fills the card, so a spacer item can push content to the bottom of a card taller than its content.
        anchors { fill: parent; margins: 22 }
        spacing: 14
    }
}
