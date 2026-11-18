pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The greeter's copy of the shell's tokens (bar/Theme.qml). It runs as the `greeter` user and
// cannot read the user's home, so the palette and wallpaper come from /var/lib/ledge-greeter,
// which the shell keeps up to date (Colors.syncGreeter).
Singleton {
    id: root

    readonly property string stateDir: Quickshell.env("LEDGE_GREETER_STATE") || "/var/lib/ledge-greeter"
    readonly property string wallpaper: stateDir + "/wallpaper"

    property var scheme: ({})
    readonly property bool ready: Object.keys(scheme).length > 0
    function get(role, fallback) { return (ready && scheme[role]) ? scheme[role] : fallback }

    FileView {
        id: colors
        path: root.stateDir + "/colors.json"
        printErrors: false
        blockLoading: true
        watchChanges: false
    }
    Component.onCompleted: {
        try { scheme = JSON.parse(colors.text()).scheme ?? {} } catch (e) {}
    }

    readonly property color bg: "#000000"
    readonly property color surface: get("surface_container_low", "#16181c")
    readonly property color surface2: get("surface_container", "#1e222a")
    readonly property color surface3: get("surface_container_high", "#23272f")
    readonly property color border: get("outline_variant", "#2c313b")
    readonly property color text: get("on_surface", "#f2f3f5")
    readonly property color textSoft: get("on_surface_variant", "#d5d9de")
    readonly property color muted: get("outline", "#a3a8b2")
    readonly property color accent: get("primary", "#a7d9a1")
    readonly property color accentInk: get("on_primary", "#0b120c")
    readonly property color attention: "#f2a65a"
    readonly property color attentionInk: "#2b1a08"
    readonly property color attentionText: "#f6c08c"
    readonly property color error: "#f6a6a0"

    readonly property string font: "Inter"
    readonly property string fontNum: "Space Grotesk"

    readonly property int fsCaption: 11
    readonly property int fsBody: 12
    readonly property int fsLabel: 13
    readonly property int fsTitle: 16
    readonly property int fsIcon: 20
    readonly property int fsClock: 132
}
