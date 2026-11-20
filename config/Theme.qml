pragma Singleton
import Quickshell
import QtQuick
import qs.services

Singleton {
    // The notches stay pure black. Neutral and accent roles follow the
    // wallpaper (Colors, via matugen); the second argument is the built-in value.
    // attention/error/rec keep fixed hues so their meaning survives any wallpaper.
    readonly property color bg: "#000000"
    readonly property color surface: Colors.get("surface_container_low", "#16181c")
    readonly property color surface2: Colors.get("surface_container", "#1e222a")
    readonly property color surface3: Colors.get("surface_container_high", "#23272f")
    readonly property color border: Colors.get("outline_variant", "#2c313b")
    readonly property color track: Colors.get("surface_container_highest", "#2f3238")
    readonly property color dim: Colors.get("surface_variant", "#3a3d44")
    readonly property color text: Colors.get("on_surface", "#f2f3f5")
    readonly property color textSoft: Colors.get("on_surface_variant", "#d5d9de")
    readonly property color muted: Colors.get("outline", "#a3a8b2")
    // Accent from the wallpaper, or the fixed one from Settings › Appearance (Colors applies it).
    readonly property bool fixedAccent: Colors.fixedAccent
    readonly property color accent: Colors.get("primary", "#a7d9a1")
    readonly property color accentInk: Colors.get("on_primary", "#0b120c")
    readonly property color accentInkMuted: Colors.ready || fixedAccent
        ? Qt.tint(accentInk, Qt.rgba(accent.r, accent.g, accent.b, 0.22)) : "#2a3a2b"
    readonly property color attention: "#f2a65a"
    readonly property color attentionInk: "#2b1a08"
    readonly property color attentionText: "#f6c08c"
    readonly property color attentionSurface: "#2b2118"
    readonly property color error: "#f6a6a0"
    // Recording state (kept apart from the orange used for screen sharing).
    readonly property color rec: "#ff5f5f"
    readonly property color recSurface: "#2a1517"
    readonly property color recButton: "#3a1a1a"
    readonly property color recText: "#ffb4b4"

    // Settings › Appearance › Tile depth: "raised" tiles get a gradient and a top highlight.
    readonly property bool raisedTiles: Prefs.appearance.tileDepth !== "flat"
    // Settings › Appearance › Reduce motion: "always", or "system" = the desktop setting.
    readonly property bool reduceMotion: Prefs.appearance.reduceMotion === "always"
        || (Prefs.appearance.reduceMotion === "system" && !Motion.systemAnimations)
    // Animation length: `ms`, or 0 under reduced motion. Use for every transition.
    function ms(n: int): int { return reduceMotion ? 0 : n }

    readonly property int barHeight: 34
    readonly property int radius: 20
    readonly property int ear: 14
    // Edge drawers float between these insets from the top/bottom screen edges.
    readonly property int drawerInset: 120
    readonly property int drawerRadius: 24
    // Pointer must rest this long (ms) on a screen edge before its drawer opens (Settings).
    readonly property int edgeDwell: Prefs.launcher.edgeDwell
    // Settings › Launcher and edges: whether an edge ("left" / "right" / "bottom") opens its drawer.
    function edgeOn(side: string): bool {
        if (Fullscreen.active && Prefs.launcher.ignoreEdgesInFullscreen) return false
        return side === "left" ? Prefs.launcher.edgeLeft
            : side === "right" ? Prefs.launcher.edgeRight : Prefs.launcher.edgeBottom
    }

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
