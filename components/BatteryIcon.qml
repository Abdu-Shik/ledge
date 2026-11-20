import QtQuick
import qs.config

// Battery glyph from the design: outlined body, terminal nub, solid fill that follows the level.
// Drawn on a 19×15 box (the design's 26×24 viewBox at 0.625).
Item {
    id: root
    property real level: 1          // 0..1
    property bool charging: false
    property color color: Theme.text

    readonly property real s: 0.625
    readonly property real ox: (19 - 26 * s) / 2

    implicitWidth: 19
    implicitHeight: 15

    // Body outline (stroke 2, centred on the 19×10 rect at 2,7)
    Rectangle {
        x: root.ox + 1 * root.s
        y: 6 * root.s
        width: 21 * root.s
        height: 12 * root.s
        radius: 3.5 * root.s
        color: "transparent"
        border { width: 2 * root.s; color: root.color }
    }
    // Terminal nub
    Rectangle {
        x: root.ox + 23.4 * root.s
        y: 10.4 * root.s
        width: 1.2 * root.s * 2
        height: 3.2 * root.s
        radius: width / 2
        color: root.color
    }
    // Fill: 4 high at 5,10; 13.4 wide when full, so the design's 82 % shows as its 11 px.
    Rectangle {
        x: root.ox + 5 * root.s
        y: 10 * root.s
        width: Math.max(root.s, 13.4 * root.s * Math.max(0, Math.min(1, root.level)))
        height: 4 * root.s
        radius: root.s
        color: root.charging ? Theme.accent : root.color
    }
}
