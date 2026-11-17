pragma Singleton
import Quickshell
import QtQuick

Singleton {
    readonly property color bg: "#000000"
    readonly property color surface: "#16181c"
    readonly property color text: "#f2f3f5"
    readonly property color muted: "#a3a8b2"
    readonly property color dim: "#3a3d44"
    readonly property color accent: "#a7d9a1"
    readonly property color attention: "#f2a65a"

    readonly property int barHeight: 34
    readonly property int radius: 20
    readonly property int ear: 14
    // Edge drawers float between these insets from the top/bottom screen edges.
    readonly property int drawerInset: 120
    readonly property int drawerRadius: 24
    // Pointer must rest this long (ms) on a screen edge before its drawer opens.
    readonly property int edgeDwell: 150

    // Wallpaper shown in workspace thumbnails (dev/run-nested.sh sets it; empty = flat colour).
    readonly property string wallpaper: Quickshell.env("LEDGE_WALLPAPER") ?? ""

    readonly property string font: "Inter"
    readonly property string fontNum: "Space Grotesk"
}
