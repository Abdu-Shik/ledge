import QtQuick
import QtQuick.Layouts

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
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 22 }
        spacing: 14
    }
}
