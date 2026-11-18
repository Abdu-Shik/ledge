import QtQuick

// One layer of the wallpaper ping-pong (see Wallpaper.qml).
Image {
    anchors.fill: parent
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    opacity: 0
}
