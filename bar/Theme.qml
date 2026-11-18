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
    readonly property color surface2: "#1e222a"
    readonly property color surface3: "#23272f"
    readonly property color border: "#2c313b"
    readonly property color track: "#2f3238"
    readonly property color textSoft: "#d5d9de"
    readonly property color accentInk: "#0b120c"
    readonly property color accentInkMuted: "#2a3a2b"
    readonly property color attentionInk: "#2b1a08"
    readonly property color attentionText: "#f6c08c"
    readonly property color attentionSurface: "#2b2118"
    readonly property color error: "#f6a6a0"
    // Recording state (kept apart from the orange used for screen sharing).
    readonly property color rec: "#ff5f5f"
    readonly property color recSurface: "#2a1517"
    readonly property color recButton: "#3a1a1a"
    readonly property color recText: "#ffb4b4"

    readonly property int barHeight: 34
    readonly property int radius: 20
    readonly property int ear: 14
    // Edge drawers float between these insets from the top/bottom screen edges.
    readonly property int drawerInset: 120
    readonly property int drawerRadius: 24
    // Pointer must rest this long (ms) on a screen edge before its drawer opens.
    readonly property int edgeDwell: 150

    // Wallpaper drawn by the shell and shown in workspace thumbnails.
    readonly property string wallpaper: Wallpapers.current

    readonly property string font: "Inter"
    readonly property string fontNum: "Space Grotesk"
    readonly property string fontMono: "JetBrainsMono Nerd Font"

    // Type scale (px).
    readonly property int fsCaption: 11
    readonly property int fsBody: 12
    readonly property int fsLabel: 13
    readonly property int fsLead: 14
    readonly property int fsTitle: 16
    readonly property int fsIcon: 20
    readonly property int fsHeading: 22
    readonly property int fsDisplay: 44
    readonly property int fsClock: 132
}
