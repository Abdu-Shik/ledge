import QtQuick
import qs.config

// Material Symbols glyph by ligature name, e.g. Icon { name: "wifi" }.
// Weight 500 and the optical size matched to the pixel size keep small glyphs as sturdy as the
// 2 px stroke icons in the design; the default 400 reads thin and undersized.
Text {
    id: root
    property string name
    property bool filled: false
    property int weight: 500
    // Pixel size copied out of `font`, so the axes below do not depend on the group they set.
    property int px: Theme.fsTitle
    onFontChanged: if (root.font.pixelSize !== px) px = root.font.pixelSize

    text: name
    color: Theme.text
    font {
        family: "Material Symbols Rounded"
        pixelSize: Theme.fsTitle
        variableAxes: ({
            "FILL": root.filled ? 1 : 0,
            "wght": root.weight,
            "opsz": Math.max(20, Math.min(48, root.px))
        })
    }
    renderType: Text.NativeRendering
}
