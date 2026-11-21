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
            root.applyTerminal(root.effective)
        }
    }

    // Terminal palette. Terminals (foot) take their 16 ANSI colours, foreground, background and
    // cursor as OSC escape sequences. Caelestia kept them in its state dir, and the fish config
    // (config.fish, tty-clock.fish, cmatrix.fish) replays that file in each new shell, so ledge
    // writes the same file and also sends it to the terminals already open.
    readonly property string termSequences: Quickshell.env("HOME") + "/.local/state/caelestia/sequences.txt"

    // Classic ANSI hues (red, green, yellow, blue, magenta, cyan) pulled toward the primary's hue
    // by half the distance, at most 15° (Material's "harmonize"), so they suit the wallpaper but
    // stay recognisable: red still reads as an error.
    readonly property var ansiHues: [0, 120, 50, 215, 300, 180]
    function harmonize(hue: real, toward: real): real {
        let d = ((toward - hue + 540) % 360) - 180
        return (hue + Math.sign(d) * Math.min(Math.abs(d) * 0.5, 15) + 360) % 360
    }
    function terminalPalette(s: var): var {
        const p = Qt.color(s.primary)
        const toward = p.hslHue < 0 ? 0 : p.hslHue * 360
        const sat = Math.max(0.45, Math.min(0.75, p.hslSaturation + 0.2))
        const hex = c => "#" + [c.r, c.g, c.b].map(v => Math.round(v * 255).toString(16).padStart(2, "0")).join("")
        const tint = (h, l) => hex(Qt.hsla(harmonize(h, toward) / 360, sat, l, 1))
        const normal = ansiHues.map(h => tint(h, 0.68))
        const bright = ansiHues.map(h => tint(h, 0.80))
        return {
            fg: s.on_surface, bg: s.surface, cursor: s.primary,
            // 16-18 are Caelestia's extras: primary, secondary, tertiary. The fish greeting
            // prints in colour 16; unset, it is the 256-colour default, black.
            ansi: [s.surface_container_highest ?? s.surface_variant].concat(normal, [s.on_surface_variant],
                   [s.outline], bright, [s.on_surface], [s.primary, s.secondary, s.tertiary])
        }
    }
    function terminalSequences(t: var): string {
        const rgb = h => "rgb:" + h.slice(1, 3) + "/" + h.slice(3, 5) + "/" + h.slice(5, 7)
        const osc = body => "\x1b]" + body + "\x1b\\"
        let out = osc("10;" + rgb(t.fg)) + osc("11;" + rgb(t.bg)) + osc("12;" + rgb(t.cursor))
        t.ansi.forEach((c, i) => { if (c) out += osc("4;" + i + ";" + rgb(c)) })
        return out
    }
    function applyTerminal(s: var) {
        if (!s.primary || !s.surface || !s.on_surface) return
        const seq = terminalSequences(terminalPalette(s))
        if (seq === lastTerminal) return
        lastTerminal = seq
        // Write the file, then send it to every terminal of this user that is open now.
        Quickshell.execDetached(["sh", "-c",
            'mkdir -p "$(dirname "$1")" && printf "%s" "$2" > "$1.tmp" && mv -f "$1.tmp" "$1" && ' +
            'for t in /dev/pts/[0-9]*; do [ -O "$t" ] && [ -w "$t" ] && cat "$1" > "$t"; done 2>/dev/null; true',
            "_", termSequences, seq])
    }
    property string lastTerminal: ""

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
