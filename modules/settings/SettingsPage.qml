import QtQuick
import QtQuick.Layouts
import qs.config

// One Settings section: title, one-line description, then its rows in a scrolling column.
// Children go into the column: SettingsPage { title: "…"; description: "…"; SomeRow {} }.
ColumnLayout {
    id: page

    property string title
    property string description
    default property alias content: column.data

    spacing: 4

    Text {
        text: page.title
        color: Theme.text
        font { family: Theme.fontNum; pixelSize: Theme.fsHeading; weight: Font.DemiBold }
    }
    Text {
        Layout.fillWidth: true
        Layout.bottomMargin: 10
        wrapMode: Text.Wrap
        text: page.description
        color: Theme.muted
        font { family: Theme.font; pixelSize: Theme.fsLabel }
    }

    Flickable {
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentHeight: column.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        ColumnLayout {
            id: column
            width: parent.width
            spacing: 8
        }
    }
}
