import QtQuick
import qs.components
import qs.config
import qs.services

// Black tab hanging from the top edge. Hovering grows it into a popup.
//   side:      "left" / "right" (flush to that top corner) or "center"
//   popupName: name used by Popups.pinned to force it open
//   screenName: this notch's screen; a pinned popup opens only on the screen it was pinned on
//   header:    content row inside the collapsed notch (height Theme.barHeight)
//   popup:     content shown below the header while expanded
Item {
    id: root

    property string side: "center"
    property string popupName: ""
    property string screenName: ""
    property real collapsedWidth: 168
    property real expandedWidth: 520
    property alias header: headerItem.data
    property alias popup: popupItem.data
    // Keep the popup laid out while closed (only faded out), so opening does not have to lay
    // out and shape all its content in the first animation frame. Content inside should then
    // react to `shown`, not to its own visibility.
    property bool keepLaidOut: false

    readonly property bool leftEar: side !== "left"
    readonly property bool rightEar: side !== "right"
    readonly property real sideMargin: 16
    readonly property real cornerMargin: 16
    // Fillet into the screen side below a corner notch; as big as the bottom radius so it
    // reads as one smooth curve, like the top ear plus bottom radius on the inner side.
    readonly property real sideEar: Theme.radius

    // Full size when expanded; the layer window is sized to this and masked to the live notch.
    readonly property real popupHeight: popupItem.childrenRect.height + 22
    readonly property real maxWidth: expandedWidth + (leftEar ? Theme.ear : 0) + (rightEar ? Theme.ear : 0)
    readonly property real maxHeight: Theme.barHeight + popupHeight + (side === "center" ? 0 : sideEar)

    // Collapsed width never drops below what the header content needs.
    readonly property real headerWidth: headerItem.children.length > 0
        ? (headerItem.children[0].implicitWidth ?? 0) + cornerMargin + sideMargin : 0
    readonly property real restWidth: Math.max(collapsedWidth, headerWidth)

    // Hover opens the popup after `openDelay` ms of resting. With hover off, a click on the
    // closed notch toggles it instead (Popups.pinned).
    property bool hoverOpens: true
    property int openDelay: 0

    property bool open: false
    readonly property bool pinnedHere: popupName !== "" && Popups.pinned === popupName
        && (Popups.pinnedScreen === "" || screenName === "" || Popups.pinnedScreen === screenName)
    readonly property bool shown: open || pinnedHere
    // The black body only; layer windows mask input to this so the empty corners stay click-through.
    readonly property Item hitItem: shape

    width: shape.width + (leftEar ? Theme.ear : 0) + (rightEar ? Theme.ear : 0)
    height: shape.height + (side === "center" ? 0 : sideEar)

    // Closes as soon as the pointer leaves (no grace period).
    Timer { id: closeTimer; interval: 0; onTriggered: root.open = false }
    Timer { id: openTimer; interval: root.openDelay; onTriggered: root.open = true }
    // Exclusive on press, so a control in the header with its own TapHandler (deeper, delivered
    // first and also exclusive) keeps its tap.
    TapHandler {
        enabled: !root.hoverOpens && root.popupName !== ""
        gesturePolicy: TapHandler.WithinBounds
        onTapped: {
            // Pinned on another screen: move it here instead of closing it.
            if (Popups.pinned === root.popupName && !root.pinnedHere) Popups.pinnedScreen = root.screenName
            else {
                Popups.toggle(root.popupName)
                if (Popups.pinned === root.popupName && root.screenName) Popups.pinnedScreen = root.screenName
            }
        }
    }

    Ear {
        visible: root.leftEar
        corner: "topRight"
        anchors { right: shape.left; top: parent.top }
    }

    Rectangle {
        id: shape
        x: root.leftEar ? Theme.ear : 0
        // Closed and open widths animate apart: the closed width springs as notch states come
        // and go, opening and tab switches ease out, and the blend between them never fights.
        property real openT: root.shown ? 1 : 0
        // Centre springs; corner notches only ease, so a badge appearing there (caps lock)
        // just extends the notch instead of bouncing it.
        property real restSpring: root.restWidth
        property real restEase: root.restWidth
        readonly property real restW: root.side === "center" ? restSpring : restEase
        property real openW: root.expandedWidth
        Behavior on openT { NumberAnimation { duration: Theme.ms(220); easing.type: Easing.OutCubic } }
        Behavior on restSpring { SpringAnimation { spring: 3.5; damping: 0.3; epsilon: 0.25 } }
        Behavior on restEase { NumberAnimation { duration: Theme.ms(180); easing.type: Easing.OutCubic } }
        Behavior on openW { NumberAnimation { duration: Theme.ms(220); easing.type: Easing.OutCubic } }
        width: restW + (openW - restW) * openT
        height: Theme.barHeight + (root.shown ? root.popupHeight : 0)
        color: Theme.bg
        clip: true
        topLeftRadius: 0
        topRightRadius: 0
        bottomLeftRadius: root.side === "left" ? 0 : Theme.radius
        bottomRightRadius: root.side === "right" ? 0 : Theme.radius

        Behavior on height { NumberAnimation { duration: Theme.ms(220); easing.type: Easing.OutCubic } }

        // Hover only on the black shape: the root also spans the ears and the side-ear band
        // below a corner notch, which are mostly transparent.
        HoverHandler {
            onHoveredChanged: {
                if (hovered) {
                    closeTimer.stop()
                    if (!root.hoverOpens) return
                    if (root.openDelay > 0) openTimer.restart()
                    else root.open = true
                } else {
                    openTimer.stop()
                    closeTimer.restart()
                }
            }
        }

        Item {
            id: headerItem
            height: Theme.barHeight
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                leftMargin: root.side === "left" ? root.cornerMargin : root.sideMargin
                rightMargin: root.side === "right" ? root.cornerMargin : root.sideMargin
            }
        }

        Item {
            id: popupItem
            height: childrenRect.height
            opacity: root.shown ? 1 : 0
            visible: root.keepLaidOut || opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.ms(160) } }
            anchors {
                top: headerItem.bottom
                topMargin: 6
                left: parent.left
                right: parent.right
                leftMargin: root.side === "left" ? root.cornerMargin : root.sideMargin
                rightMargin: root.side === "right" ? root.cornerMargin : root.sideMargin
            }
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
        size: root.sideEar
        anchors { left: shape.left; top: shape.bottom }
    }
    Ear {
        visible: root.side === "right"
        corner: "topRight"
        size: root.sideEar
        anchors { right: shape.right; top: shape.bottom }
    }
}
