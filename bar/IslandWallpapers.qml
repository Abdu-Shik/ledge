import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Qt.labs.folderlistmodel

// Wallpapers tab: cyclic carousel. The centred image is the current wallpaper; scroll,
// arrow keys, the arrows or a click on a neighbour move it, and it applies once it settles.
Item {
    id: root
    width: parent.width
    implicitHeight: col.implicitHeight + 4

    readonly property int itemW: 224
    readonly property int itemH: 134
    readonly property int step: 205          // distance between item centres on the path
    readonly property int slots: Math.min(7, Wallpapers.folder.count)
    property bool syncing: false

    // Put the carousel on the wallpaper that is currently set.
    function sync() {
        const m = Wallpapers.folder
        for (let i = 0; i < m.count; i++) {
            if (m.get(i, "filePath") === Wallpapers.current) {
                syncing = true
                view.currentIndex = i
                syncing = false
                return
            }
        }
    }
    Connections { target: Wallpapers.folder; function onCountChanged() { root.sync() } }
    Connections { target: Wallpapers; function onCurrentChanged() { if (!view.moving) root.sync() } }
    Component.onCompleted: sync()

    Timer {
        id: applyTimer
        interval: 350
        onTriggered: {
            const p = Wallpapers.folder.get(view.currentIndex, "filePath")
            if (p && p !== Wallpapers.current) Wallpapers.set(p)
        }
    }

    Text {
        visible: Wallpapers.folder.count === 0
        anchors.centerIn: parent
        text: "No images in ~/Pictures/Wallpapers"
        color: Theme.muted
        font { family: Theme.font; pixelSize: Theme.fsLabel }
    }

    ColumnLayout {
        id: col
        visible: Wallpapers.folder.count > 0
        width: parent.width
        spacing: 12

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: root.itemH + 8
            clip: true

            PathView {
                id: view
                anchors.fill: parent
                model: Wallpapers.folder
                pathItemCount: root.slots
                preferredHighlightBegin: 0.5
                preferredHighlightEnd: 0.5
                highlightRangeMode: PathView.StrictlyEnforceRange
                highlightMoveDuration: 300
                snapMode: PathView.SnapToItem
                focus: root.visible
                onCurrentIndexChanged: if (!root.syncing) applyTimer.restart()

                Keys.onLeftPressed: decrementCurrentIndex()
                Keys.onRightPressed: incrementCurrentIndex()
                WheelHandler {
                    onWheel: e => (e.angleDelta.y > 0 || e.angleDelta.x > 0) ? view.decrementCurrentIndex() : view.incrementCurrentIndex()
                }

                // Items sit `step` apart; the path is wider than the view so the outer slots clip away.
                readonly property real span: root.step * Math.max(1, root.slots)
                readonly property real x0: width / 2 - span / 2
                function px(f) { return x0 + f * span }
                readonly property real u: 1 / Math.max(1, root.slots)

                path: Path {
                    startX: view.px(0); startY: view.height / 2
                    PathAttribute { name: "sc"; value: 0.4 }
                    PathAttribute { name: "op"; value: 0 }
                    PathLine { x: view.px(0.5 - 3 * view.u); y: view.height / 2 }
                    PathAttribute { name: "sc"; value: 0.4 }
                    PathAttribute { name: "op"; value: 0 }
                    PathLine { x: view.px(0.5 - 2 * view.u); y: view.height / 2 }
                    PathAttribute { name: "sc"; value: 0.52 }
                    PathAttribute { name: "op"; value: 0.38 }
                    PathLine { x: view.px(0.5 - view.u); y: view.height / 2 }
                    PathAttribute { name: "sc"; value: 0.72 }
                    PathAttribute { name: "op"; value: 0.7 }
                    PathLine { x: view.px(0.5); y: view.height / 2 }
                    PathAttribute { name: "sc"; value: 1 }
                    PathAttribute { name: "op"; value: 1 }
                    PathLine { x: view.px(0.5 + view.u); y: view.height / 2 }
                    PathAttribute { name: "sc"; value: 0.72 }
                    PathAttribute { name: "op"; value: 0.7 }
                    PathLine { x: view.px(0.5 + 2 * view.u); y: view.height / 2 }
                    PathAttribute { name: "sc"; value: 0.52 }
                    PathAttribute { name: "op"; value: 0.38 }
                    PathLine { x: view.px(0.5 + 3 * view.u); y: view.height / 2 }
                    PathAttribute { name: "sc"; value: 0.4 }
                    PathAttribute { name: "op"; value: 0 }
                    PathLine { x: view.px(1); y: view.height / 2 }
                    PathAttribute { name: "sc"; value: 0.4 }
                    PathAttribute { name: "op"; value: 0 }
                }

                delegate: Rectangle {
                    id: item
                    required property int index
                    required property string filePath
                    width: root.itemW
                    height: root.itemH
                    radius: 14
                    color: Theme.surface
                    scale: PathView.sc
                    opacity: PathView.op
                    z: PathView.isCurrentItem ? 10 : 0

                    // Rounded-corner mask for the image.
                    Item {
                        id: mask
                        anchors.fill: parent
                        layer.enabled: true
                        visible: false
                        Rectangle { anchors.fill: parent; radius: item.radius }
                    }
                    Image {
                        id: img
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
                        border { width: item.PathView.isCurrentItem ? 2 : 0; color: Theme.accent }
                    }
                    TapHandler { onTapped: view.currentIndex = item.index }
                }
            }

            // Fade the ends so the loop has no hard edge.
            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: 70
                gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Theme.bg } GradientStop { position: 1; color: "transparent" } }
            }
            Rectangle {
                anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                width: 70
                gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: Theme.bg } }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 14

            Repeater {
                model: [{ icon: "chevron_left", step: -1 }]
                Rectangle {
                    required property var modelData
                    Layout.preferredWidth: 32; Layout.preferredHeight: 32; radius: 16
                    color: arrowHover.hovered ? Theme.surface3 : Theme.surface
                    Icon { anchors.centerIn: parent; name: parent.modelData.icon }
                    HoverHandler { id: arrowHover }
                    TapHandler { onTapped: view.decrementCurrentIndex() }
                }
            }
            ColumnLayout {
                Layout.preferredWidth: 300
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideMiddle
                    text: Wallpapers.folder.count > 0 ? Wallpapers.folder.get(view.currentIndex, "fileName") ?? "" : ""
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                }
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: (view.currentIndex + 1) + " / " + Wallpapers.folder.count + " · applied to all screens"
                    color: Theme.muted
                    font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.Medium }
                }
            }
            Rectangle {
                Layout.preferredWidth: 32; Layout.preferredHeight: 32; radius: 16
                color: arrowHover2.hovered ? Theme.surface3 : Theme.surface
                Icon { anchors.centerIn: parent; name: "chevron_right" }
                HoverHandler { id: arrowHover2 }
                TapHandler { onTapped: view.incrementCurrentIndex() }
            }
        }
    }
}
