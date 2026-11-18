import Quickshell
import Quickshell.Wayland
import QtQuick

// Wallpaper layer, one per screen. Sits below every window; a change crossfades.
PanelWindow {
    id: win

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: Theme.bg
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "ledge-wallpaper"

    readonly property size decodeSize: Qt.size(width * screen.devicePixelRatio, height * screen.devicePixelRatio)

    // Bottom holds the previous image; top fades in over it.
    Image {
        id: below
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        sourceSize: win.decodeSize
    }
    Image {
        id: above
        anchors.fill: parent
        source: "file://" + Theme.wallpaper
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize: win.decodeSize
        opacity: 0

        property string shown: ""
        onStatusChanged: if (status === Image.Ready) {
            below.source = shown
            shown = source
            opacity = 0
            fade.restart()
        }
        NumberAnimation { id: fade; target: above; property: "opacity"; to: 1; duration: 350 }
    }
}
