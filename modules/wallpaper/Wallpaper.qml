import Quickshell
import Quickshell.Wayland
import QtQuick
import qs.config

// Wallpaper layer, one per screen. Sits below every window.
// Two images ping-pong: a new one loads hidden on top of the current one and fades in only
// once it is ready, so the old wallpaper stays visible while the new one decodes.
PanelWindow {
    id: win

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: Theme.bg
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "ledge-wallpaper"

    readonly property size decodeSize: Qt.size(width * screen.devicePixelRatio, height * screen.devicePixelRatio)
    readonly property string wanted: "file://" + Theme.wallpaper

    property bool aFront: true
    readonly property Image front: aFront ? imgA : imgB
    readonly property Image back: aFront ? imgB : imgA

    // The faded-in image becomes the front; the old front goes hidden, or it would sit on top.
    function swap() {
        const old = front
        aFront = !aFront
        old.opacity = 0
    }
    function show() {
        if (front.source == wanted && !fade.running) return
        // A fade still running: finish it at once, then start the next one.
        if (fade.running) { fade.stop(); back.opacity = 1; swap() }
        if (front.source == wanted) return
        back.opacity = 0
        back.source = wanted
        // Already decoded (cached): no status change will come.
        if (back.status === Image.Ready) fadeIn()
    }
    function fadeIn() {
        fade.target = back
        fade.restart()
    }

    onWantedChanged: show()
    Component.onCompleted: { imgA.source = wanted; imgA.opacity = 1 }

    WallpaperImage {
        id: imgA
        sourceSize: win.decodeSize
        z: win.aFront ? 0 : 1
        onStatusChanged: if (status === Image.Ready && win.back === this && source == win.wanted) win.fadeIn()
    }
    WallpaperImage {
        id: imgB
        sourceSize: win.decodeSize
        z: win.aFront ? 1 : 0
        onStatusChanged: if (status === Image.Ready && win.back === this && source == win.wanted) win.fadeIn()
    }

    NumberAnimation {
        id: fade
        property: "opacity"
        to: 1
        duration: Theme.ms(350)
        onFinished: win.swap()
    }
}
