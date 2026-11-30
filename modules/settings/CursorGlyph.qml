import Quickshell
import Quickshell.Io
import QtQuick

// One Bibata cursor shape drawn in given colours, for the Cursor settings previews. Reads the
// vendored SVG (theme/cursor/svg/<shape>.svg) and swaps its placeholder colours the same way
// theme/cursor/cursor.py does: #00FF00 fill, #0000FF outline, #FF0000 the busy spinner's disc.
Image {
    id: root

    property string shape: "left_ptr"
    property color fill: "black"
    property color outline: "white"
    property color spinner: fill
    property int size: 34

    function hex(c) { return c.toString().slice(0, 7) }  // drop alpha ("#rrggbb")

    width: size
    height: size
    sourceSize: Qt.size(size, size)
    smooth: true
    asynchronous: true
    property string raw: ""
    source: raw
        ? "data:image/svg+xml;utf8," + encodeURIComponent(raw
            .replace(/#00FF00/gi, hex(fill)).replace(/#0000FF/gi, hex(outline)).replace(/#FF0000/gi, hex(spinner)))
        : ""

    FileView {
        id: svg
        path: Quickshell.shellPath("theme/cursor/svg/" + root.shape + ".svg")
        blockLoading: true
        onLoaded: root.raw = text()
    }
    Component.onCompleted: if (!raw) raw = svg.text()
}
