import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Qt.labs.folderlistmodel
import qs.components
import qs.config
import qs.services

// Wallpapers tab: cyclic carousel. The centred image is the current wallpaper; scroll,
// arrow keys, the arrows or a click on a neighbour move it, and it applies once it settles.
// Works for any number of images: with few of them the ring is simply shorter.
Item {
    id: root
    width: parent.width
    implicitHeight: col.implicitHeight + 4

    // Centre of the finished tab (780 px notch minus 2 × 16 px padding). The popup is as wide as
    // the notch is while it grows open, so centring on the live width made the items slide right.
    readonly property real centre: 748 / 2
    readonly property int itemW: 224
    readonly property int itemH: 134
    // Distance of each slot's centre from the middle, and its scale / opacity (slot 0 = current).
    readonly property var dist: [0, 200, 346, 457]
    readonly property var scales: [1, 0.72, 0.52, 0.4]
    readonly property var fades: [1, 0.8, 0.5, 0.2]

    readonly property int count: Wallpapers.folder.count
    property int current: 0
    property bool syncing: false

    function move(by) {
        if (count < 2) return
        current = ((current + by) % count + count) % count
    }

    // Put the carousel on the wallpaper that is currently set.
    function sync() {
        const m = Wallpapers.folder
        for (let i = 0; i < m.count; i++) {
            if (m.get(i, "filePath") === Wallpapers.current) {
                syncing = true
                current = i
                syncing = false
                return
            }
        }
        if (current >= count) current = 0
    }
    onCurrentChanged: if (!syncing) applyTimer.restart()
    Connections { target: Wallpapers.folder; function onCountChanged() { root.sync() } }
    // Follow wallpaper changes made elsewhere (IPC), but not our own: by the time our apply
    // lands the carousel may already have moved on, and syncing would yank it back.
    property string lastApplied: ""
    Connections {
        target: Wallpapers
        function onCurrentChanged() {
            if (Wallpapers.current !== root.lastApplied && !applyTimer.running) root.sync()
        }
    }
    Component.onCompleted: sync()

    Timer {
        id: applyTimer
        // Longer than the gap between wheel/drag steps, so images scrolled past are never applied.
        interval: 500
        onTriggered: {
            const p = Wallpapers.folder.get(root.current, "filePath")
            if (p && p !== Wallpapers.current) { root.lastApplied = p; Wallpapers.set(p) }
        }
    }

    focus: visible
    Keys.onLeftPressed: move(-1)
    Keys.onRightPressed: move(1)

    Text {
        visible: root.count === 0
        anchors.centerIn: parent
        text: "No images in ~/Pictures/Wallpapers"
        color: Theme.muted
        font { family: Theme.font; pixelSize: Theme.fsLabel }
    }

    ColumnLayout {
        id: col
        visible: root.count > 0
        width: parent.width
        spacing: 10

        Item {
            id: stage
            Layout.fillWidth: true
            Layout.preferredHeight: root.itemH + 8
            clip: true

            // Mouse wheel: one notch (120) = one image. Touchpads send many small deltas,
            // so they are summed and every 100 units moves one image.
            MouseArea {
                id: wheel
                anchors.fill: parent
                acceptedButtons: Qt.NoButton      // wheel only: clicks and drags go to the handlers below
                cursorShape: undefined   // MouseArea sets an arrow cursor by default; unset it so the items below keep theirs
                property real acc: 0
                onWheel: e => {
                    const d = Math.abs(e.angleDelta.x) > Math.abs(e.angleDelta.y) ? e.angleDelta.x : e.angleDelta.y
                    acc += d
                    while (acc >= 100) { root.move(-1); acc -= 100 }
                    while (acc <= -100) { root.move(1); acc += 100 }
                    wheelIdle.restart()
                    e.accepted = true
                }
            }
            Timer { id: wheelIdle; interval: 250; onTriggered: wheel.acc = 0 }

            // Click-drag (or touch-drag) the strip: every 90px moves one image.
            DragHandler {
                id: drag
                target: null
                property real done: 0
                onActiveChanged: done = 0
                onTranslationChanged: {
                    const steps = Math.trunc(translation.x / 90)
                    if (steps !== done) { root.move(-(steps - done)); done = steps }
                }
            }

            Repeater {
                model: Wallpapers.folder
                delegate: Rectangle {
                    id: item
                    required property int index
                    required property string filePath

                    // Signed position relative to the centred image, wrapped around the ring.
                    readonly property int off: {
                        let o = index - root.current
                        if (o > root.count / 2) o -= root.count
                        if (o < -root.count / 2) o += root.count
                        return o
                    }
                    readonly property int slot: Math.min(3, Math.abs(off))
                    readonly property bool far: Math.abs(off) > 3

                    width: root.itemW
                    height: root.itemH
                    y: 4
                    x: root.centre - width / 2 + (off < 0 ? -1 : 1) * (far ? root.dist[3] + 140 : root.dist[slot])
                    scale: root.scales[slot]
                    opacity: far ? 0 : root.fades[slot]
                    visible: opacity > 0.01
                    z: 10 - slot
                    radius: 14
                    color: Theme.surface

                    Behavior on x { NumberAnimation { duration: Theme.ms(300); easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: Theme.ms(300); easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: Theme.ms(240) } }

                    // Rounded-corner mask for the image.
                    Item {
                        id: mask
                        anchors.fill: parent
                        layer.enabled: true
                        visible: false
                        Rectangle { anchors.fill: parent; radius: item.radius }
                    }
                    Image {
                        anchors.fill: parent
                        source: "file://" + item.filePath
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize: Qt.size(root.itemW * 2, root.itemH * 2)
                        layer.enabled: true
                        layer.effect: MultiEffect { maskEnabled: true; maskSource: mask }
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: "transparent"
                        border { width: item.off === 0 ? 2 : 0; color: Theme.accent }
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.current = item.index }
                }
            }

            // Fade the ends so the loop has no hard edge.
            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: 60
                z: 20
                gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Theme.bg } GradientStop { position: 1; color: "transparent" } }
            }
            Rectangle {
                anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                width: 60
                z: 20
                gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: Theme.bg } }
            }
        }

        // Arrows sit right next to the name.
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: 360
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 30; Layout.preferredHeight: 30; radius: 15
                opacity: root.count > 1 ? 1 : 0.35
                color: prevHover.hovered && root.count > 1 ? Theme.surface3 : Theme.surface
                Icon { anchors.centerIn: parent; name: "chevron_left" }
                HoverHandler { id: prevHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.move(-1) }
            }
            ColumnLayout {
                Layout.preferredWidth: 260
                Layout.maximumWidth: 260
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideMiddle
                    text: root.count > 0 ? (Wallpapers.folder.get(root.current, "fileName") ?? "") : ""
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                }
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: (root.current + 1) + " / " + root.count + " · applied to all screens"
                    color: Theme.muted
                    font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.Medium }
                }
            }
            Rectangle {
                Layout.preferredWidth: 30; Layout.preferredHeight: 30; radius: 15
                opacity: root.count > 1 ? 1 : 0.35
                color: nextHover.hovered && root.count > 1 ? Theme.surface3 : Theme.surface
                Icon { anchors.centerIn: parent; name: "chevron_right" }
                HoverHandler { id: nextHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.move(1) }
            }
        }
    }
}
