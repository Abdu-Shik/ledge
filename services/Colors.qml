pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import qs.config

// Material You palette generated from the current wallpaper by matugen
// (https://github.com/InioX/matugen). The last palette is cached in
// ~/.config/ledge/colors.json so the shell starts with it before matugen runs.
// Without matugen, or on any failure, `ready` stays false and Theme uses its
// built-in palette. A fixed accent (Settings › Appearance) overrides the accent roles;
// the result also goes to Hyprland's colour file and to the login greeter.
Singleton {
    id: root

    readonly property string cachePath: Wallpapers.stateDir + "/colors.json"
    // Hyprland's colour file (Caelestia layout: camelCase role = "rrggbb").
    // Borders, groups and shadows read it, so window outlines follow the palette.
    readonly property string hyprScheme: Quickshell.env("HOME") + "/.config/hypr/scheme/current.lua"
    // LEDGE_STATIC_COLORS=1 keeps the built-in palette.
    readonly property bool enabled: !Quickshell.env("LEDGE_STATIC_COLORS")

    // Material role name (snake_case) -> "#rrggbb", dark scheme, as matugen made it.
    property var scheme: ({})
    property string source: ""
    readonly property bool ready: enabled && Object.keys(scheme).length > 0

    // Settings › Appearance › Accent source "Fixed": the accent roles come from the chosen colour
    // instead of the wallpaper. `effective` is what the shell, Hyprland and the greeter all use.
    readonly property bool fixedAccent: Prefs.appearance.accentSource === "fixed"
    readonly property var overrides: {
        if (!fixedAccent) return {}
        const a = Qt.color(Prefs.appearance.accent)
        const hex = c => "#" + [c.r, c.g, c.b].map(v => Math.round(v * 255).toString(16).padStart(2, "0")).join("")
        return {
            primary: hex(a),
            surface_tint: hex(a),
            on_primary: hex(Qt.darker(a, 9)),
            inverse_primary: hex(Qt.darker(a, 2.6))
        }
    }
    readonly property var effective: Object.assign({}, ready ? scheme : {}, overrides)

    function get(role: string, fallback: color): color {
        const v = effective[role]
        return v ? v : fallback
    }

    // Push `effective` to Hyprland and the greeter once it settles (and only after Prefs is read,
    // so startup does not flash the wallpaper accent into them first).
    onEffectiveChanged: if (Prefs.loaded) publish.restart()
    Connections {
        target: Prefs
        function onLoadedChanged() { if (Prefs.loaded) publish.restart() }
    }
    Timer {
        id: publish
        interval: 300
        onTriggered: {
            if (!root.enabled || Object.keys(root.effective).length === 0) return
            root.applyHypr(root.effective)
            Quickshell.execDetached(["mkdir", "-p", Wallpapers.stateDir])
            greeterFile.setText(JSON.stringify({ source: root.source, scheme: root.effective }) + "\n")
        }
    }

    // matugen 2.x: colors.dark.<role> = "#hex"
    // matugen 3.x+: colors.<role>.dark = { color: "#hex" } (or a bare "#hex")
    function parse(text: string): var {
        const colors = JSON.parse(text).colors
        if (!colors) return null
        const out = {}
        if (colors.dark && typeof colors.dark.primary === "string") {
            for (const k in colors.dark) out[k] = colors.dark[k]
        } else {
            for (const k in colors) {
                let v = colors[k]
                v = v && (v.dark ?? v.default ?? v)
                if (v && typeof v === "object") v = v.color ?? v.hex
                if (typeof v === "string") out[k] = v
            }
        }
        return out.primary ? out : null
    }

    // Rewrites only the roles matugen produced; other keys (term*, catppuccin
    // names...) stay. Writes and reloads Hyprland only when something changed.
    property var hyprPending: null

    function applyHypr(s: var) {
        hyprPending = s
        hypr.reload()
    }

    function patchHypr() {
        const s = hyprPending
        hyprPending = null
        const before = hypr.text()
        if (!s || !before) return
        let text = before
        for (const k in s) {
            const camel = k.replace(/_([a-z])/g, (m, c) => c.toUpperCase())
            const re = new RegExp("^(\\s*" + camel + "\\s*=\\s*\")[0-9a-fA-F]{6}(\")", "m")
            text = text.replace(re, "$1" + s[k].replace("#", "").toLowerCase() + "$2")
        }
        if (text !== before) hypr.setText(text)
    }

    // Flag sets tried in order: newer matugen asks which source color to use
    // unless given an index; older builds reject that flag.
    readonly property var attempts: [
        ["--dry-run", "--source-color-index", "0"],
        ["--dry-run"],
        []
    ]
    property int attempt: 0
    // Start (or restart) only once the previous run has fully exited.
    property bool pending: false

    function generate() {
        if (!enabled || !Wallpapers.current) return
        attempt = 0
        start()
    }

    function start() {
        pending = true
        if (gen.running) gen.running = false
        else run()
    }

    function run() {
        pending = false
        gen.command = ["matugen", "image", Wallpapers.current, "-m", "dark", "--json", "hex"]
            .concat(attempts[attempt])
        gen.target = Wallpapers.current
        gen.running = true
    }

    Process {
        id: gen
        property string target: ""
        onRunningChanged: if (!running && root.pending) root.run()
        stdout: StdioCollector {
            id: out
            onStreamFinished: {
                // A run killed for a newer wallpaper: its output is stale.
                if (root.pending || gen.target !== Wallpapers.current) return
                let s = null
                try { s = root.parse(out.text) } catch (e) {}
                if (s) {
                    root.scheme = s
                    root.source = gen.target
                    Quickshell.execDetached(["mkdir", "-p", Wallpapers.stateDir])
                    cache.setText(JSON.stringify({ source: gen.target, scheme: s }) + "\n")
                } else if (root.attempt < root.attempts.length - 1) {
                    root.attempt++
                    root.start()
                }
            }
        }
    }

    FileView {
        id: cache
        printErrors: false
        path: root.cachePath
        blockLoading: true
        watchChanges: false
    }

    // `effective` as the greeter reads it ({ source, scheme }); copied to its state dir on save.
    FileView {
        id: greeterFile
        printErrors: false
        path: Wallpapers.stateDir + "/greeter-colors.json"
        watchChanges: false
        onSaved: root.syncGreeter()
    }

    // The login greeter (greeter/, dist/install-greeter.sh) cannot read the home directory, so
    // copy the palette and wallpaper to its state dir. Skipped when it is not installed.
    function syncGreeter() {
        Quickshell.execDetached(["sh", "-c",
            'd=/var/lib/ledge-greeter; [ -w "$d" ] || exit 0; ' +
            'cmp -s "$1" "$d/colors.json" || cp -f "$1" "$d/colors.json"; ' +
            '[ -f "$2" ] && { cmp -s "$2" "$d/wallpaper" || { cp -f "$2" "$d/wallpaper.tmp" && mv -f "$d/wallpaper.tmp" "$d/wallpaper"; }; }',
            "_", greeterFile.path, Wallpapers.current])
    }

    FileView {
        id: hypr
        printErrors: false
        path: root.hyprScheme
        watchChanges: false
        onLoaded: if (root.hyprPending) root.patchHypr()
        onSaved: Quickshell.execDetached(["hyprctl", "reload"])
    }

    Connections {
        target: Wallpapers
        function onCurrentChanged() { if (Wallpapers.current !== root.source) root.generate() }
    }

    Component.onCompleted: {
        if (!enabled) return
        try {
            const c = JSON.parse(cache.text())
            scheme = c.scheme ?? {}
            source = c.source ?? ""
        } catch (e) {}
        if (source !== Wallpapers.current) generate()
    }
}
