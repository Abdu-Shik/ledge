import QtQuick

// Black tab hanging from the top edge.
// side: "left" (flush to top-left corner), "center", or "right" (flush to top-right corner).
Item {
    id: root
    property string side: "center"
    property alias content: body.data
    property real contentWidth: 160

    readonly property bool leftEar: side !== "left"
    readonly property bool rightEar: side !== "right"

    implicitWidth: contentWidth + (leftEar ? Theme.ear : 0) + (rightEar ? Theme.ear : 0)
    implicitHeight: Theme.barHeight + ((side === "center") ? 0 : Theme.ear)

    Ear {
        visible: root.leftEar
        corner: "topRight"
        anchors { right: shape.left; top: parent.top }
    }

    Rectangle {
        id: shape
        x: root.leftEar ? Theme.ear : 0
        width: root.contentWidth
        height: Theme.barHeight
        color: Theme.bg
        topLeftRadius: 0
        topRightRadius: 0
        bottomLeftRadius: root.side === "left" ? 0 : Theme.radius
        bottomRightRadius: root.side === "right" ? 0 : Theme.radius

        Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Item {
            id: body
            anchors.fill: parent
            anchors.leftMargin: root.side === "left" ? 20 : 16
            anchors.rightMargin: root.side === "right" ? 20 : 16
        }
    }

    Ear {
        visible: root.rightEar
        corner: "topLeft"
        anchors { left: shape.right; top: parent.top }
    }

    // Corner notches also curve into the side edge below them.
    Ear {
        visible: root.side === "left"
        corner: "topLeft"
        anchors { left: shape.left; top: shape.bottom }
    }
    Ear {
        visible: root.side === "right"
        corner: "topRight"
        anchors { right: shape.right; top: shape.bottom }
    }
}
