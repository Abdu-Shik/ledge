import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// One Settings section: title, one-line description, then its rows in a scrolling column.
// Children go into the column: SettingsPage { title: "…"; description: "…"; SomeRow {} }.
ColumnLayout {
    id: page

    property string title
    property string description
    // Nested page: the section it belongs to. Shows "‹ <parentTitle>" above the title, which
    // goes back to that section.
    property string parentTitle: ""
    default property alias content: column.data

    spacing: 4

    Rectangle {
        visible: page.parentTitle !== ""
        Layout.leftMargin: -8
        Layout.bottomMargin: 4
        implicitWidth: crumb.implicitWidth + 16
        implicitHeight: 28
        radius: 9
        color: crumbHover.hovered ? Theme.surface : "transparent"
        RowLayout {
            id: crumb
            anchors.centerIn: parent
            spacing: 4
            LineIcon { path: "M15 18l-6-6 6-6"; size: 14; color: crumbHover.hovered ? Theme.text : Theme.muted }
            Text {
                text: page.parentTitle
                color: crumbHover.hovered ? Theme.text : Theme.muted
                font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium }
            }
        }
        HoverHandler { id: crumbHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: Popups.settingsSub = "" }
    }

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

        // Flickable's own wheel step is ~24 px per notch; use the launcher's (180 px, touchpads 2×).
        WheelHandler {
            target: null
            onWheel: e => {
                const f = parent
                const dy = e.pixelDelta.y !== 0 ? e.pixelDelta.y * 2 : e.angleDelta.y / 120 * 180
                f.contentY = Math.max(0, Math.min(f.contentY - dy, Math.max(0, f.contentHeight - f.height)))
            }
        }

        ColumnLayout {
            id: column
            width: parent.width
            spacing: 8
        }
    }
}
