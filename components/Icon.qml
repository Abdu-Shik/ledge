import QtQuick
import qs.config

// Material Symbols glyph by ligature name, e.g. Icon { name: "wifi" }.
Text {
    property string name
    property bool filled: false

    text: name
    color: Theme.text
    font {
        family: "Material Symbols Rounded"
        pixelSize: Theme.fsTitle
        variableAxes: ({ "FILL": filled ? 1 : 0 })
    }
    renderType: Text.NativeRendering
}
