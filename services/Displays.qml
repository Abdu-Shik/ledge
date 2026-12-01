pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

// Display configuration: reads the live monitor state from Hyprland, keeps an editable draft,
// applies it with hl.monitor{} through `hyprctl eval`, and reverts after 15 s unless kept.
// A kept change is also written to ~/.config/hypr/user/monitors.lua (loaded by hypr-user.lua),
// so a config reload, a replug or a restart brings the same layout back.
Singleton {
    id: root

    // Edited configuration, one entry per monitor:
    // { name, desc, builtin, modes: [{w,h,hz}], w, h, hz, scale, transform, x, y, vrr, tenBit, disabled, mirror }
    property var draft: []
    property string mode: "extend"          // "extend" | "mirror" | "external" | "builtin"
    property string selected: ""            // monitor name shown in the detail section
    // Screen whose image the others copy in mirror mode. Defaults to the built-in panel; the last
    // choice is kept for as long as the shell runs.
    property string mirrorSource: ""
    // Extend arrangement, name -> { x, y }. Kept apart from the draft so switching to another mode
    // and back returns the screens to where they were. Updated from the live state while extended
    // and by dragging.
    property var arrangement: ({})

    // "Keep these settings?" state
    property bool confirming: false
    property int countdown: 0
    property var previous: []               // config to return to if not kept
    readonly property int revertSeconds: 15

    // Live state as last read from Hyprland (what Revert returns to).
    property var live: []

    // ---- reading ----------------------------------------------------------------------------
    // `hyprctl monitors all -j` is used because Quickshell's monitor list leaves out screens that
    // are mirrored or switched off, and we need those to switch them back on.

    function parseModes(list) {
        const out = []
        for (const m of list ?? []) {
            const r = m.match(/^(\d+)x(\d+)@([\d.]+)Hz$/)
            if (r) out.push({ w: parseInt(r[1]), h: parseInt(r[2]), hz: parseFloat(r[3]) })
        }
        return out
    }

    function isBuiltin(name) { return /^(eDP|LVDS|DSI)/i.test(name) }

    function parseAll(json) {
        let arr
        try { arr = JSON.parse(json) } catch (e) { return [] }
        const byId = {}
        for (const o of arr) byId[String(o.id)] = o
        return arr.map(o => {
            const modes = parseModes(o.availableModes)
            return {
                name: o.name,
                desc: [o.make, o.model].filter(x => x).join(" ") || (o.description ?? ""),
                builtin: isBuiltin(o.name),
                modes,
                w: o.width || modes[0]?.w || 1920, h: o.height || modes[0]?.h || 1080,
                hz: o.refreshRate || modes[0]?.hz || 60,
                scale: o.scale ?? 1,
                transform: o.transform ?? 0,
                x: o.x ?? 0, y: o.y ?? 0,
                vrr: !!o.vrr,
                tenBit: (o.currentFormat ?? "").indexOf("2101010") >= 0,
                disabled: !!o.disabled,
                mirror: (o.mirrorOf ?? "none") === "none" ? "" : (byId[String(o.mirrorOf)]?.name ?? "")
            }
        })
    }

    function modeOf(cfgs) {
        if (cfgs.some(c => c.mirror !== "")) return "mirror"
        const off = cfgs.filter(c => c.disabled)
        if (off.length > 0) return off.every(c => c.builtin) ? "external" : "builtin"
        return "extend"
    }

    // Read the live state; with `adopt` also replace the draft with it (opening the page, Reset).
    property bool adopt: false
    function load(adoptDraft) {
        adopt = adoptDraft ?? true
        reader.running = true
    }
    Process {
        id: reader
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                const cfgs = root.parseAll(text)
                if (cfgs.length === 0) return
                root.live = cfgs
                if (!root.adopt) return
                root.draft = cfgs.map(c => Object.assign({}, c))
                root.mode = root.modeOf(cfgs)
                if (root.mode === "extend" || Object.keys(root.arrangement).length === 0) {
                    const a = {}
                    for (const c of cfgs) a[c.name] = { x: c.x, y: c.y }
                    root.arrangement = a
                }
                const mirrored = cfgs.find(c => c.mirror !== "")
                if (mirrored) root.mirrorSource = mirrored.mirror
                else if (!cfgs.find(c => c.name === root.mirrorSource))
                    root.mirrorSource = (cfgs.find(c => c.builtin) ?? cfgs[0]).name
                if (!cfgs.find(c => c.name === root.selected))
                    root.selected = (cfgs.find(c => !c.builtin && !c.disabled) ?? cfgs[0]).name
            }
        }
    }

    // ---- editing ----------------------------------------------------------------------------

    function find(name) { return draft.find(c => c.name === name) ?? null }

    function edit(name, changes) {
        draft = draft.map(c => c.name === name ? Object.assign({}, c, changes) : c)
        if (mode === "extend" && (changes.x !== undefined || changes.y !== undefined)) {
            const c = find(name)
            const a = Object.assign({}, arrangement)
            a[name] = { x: c.x, y: c.y }
            arrangement = a
        }
    }

    // Logical size (what the monitor occupies in the layout).
    function logical(c) {
        const swap = c.transform % 2 === 1
        return { w: (swap ? c.h : c.w) / c.scale, h: (swap ? c.w : c.h) / c.scale }
    }

    function setMode(m) {
        mode = m
        // Every mode starts from the extend arrangement, so no mode leaves its positions behind.
        const next = draft.map(c => Object.assign({}, c, { disabled: false, mirror: "" }, arrangement[c.name] ?? {}))
        const external = next.find(c => !c.builtin) ?? next[0]
        if (m === "external") next.forEach(c => { if (c.builtin && next.length > 1) c.disabled = true })
        else if (m === "builtin") next.forEach(c => { if (!c.builtin && next.some(x => x.builtin)) c.disabled = true })
        else if (m === "mirror") {
            const src = next.find(c => c.name === mirrorSource) ?? next.find(c => c.builtin) ?? next[0]
            mirrorSource = src.name
            next.forEach(c => { if (c !== src) { c.mirror = src.name; c.x = src.x; c.y = src.y } })
        }
        if (m === "extend") {
            // Only when the remembered arrangement overlaps (e.g. it came from a mirrored state):
            // lay the screens out left to right, built-in first.
            const on = next.filter(c => !c.disabled)
            const overlapping = on.some((a, i) => on.some((b, j) => i < j && a.x < b.x + logical(b).w && b.x < a.x + logical(a).w
                                                                      && a.y < b.y + logical(b).h && b.y < a.y + logical(a).h))
            if (overlapping) {
                let x = 0
                for (const c of on.sort((a, b) => (b.builtin ? 1 : 0) - (a.builtin ? 1 : 0))) { c.x = x; c.y = 0; x += Math.round(logical(c).w) }
                const a = {}
                for (const c of next) a[c.name] = { x: c.x, y: c.y }
                arrangement = a
            }
        }
        draft = next
    }

    function setMirrorSource(name) {
        mirrorSource = name
        if (mode === "mirror") setMode("mirror")
    }

    // ---- applying ---------------------------------------------------------------------------

    function ruleFor(c, mirrorTarget) {
        const q = s => JSON.stringify(s)
        if (c.disabled) return `hl.monitor({ output = ${q(c.name)}, disabled = true })`
        const mode = `${c.w}x${c.h}@${Number(c.hz).toFixed(2)}`
        let r = `hl.monitor({ output = ${q(c.name)}, mode = ${q(mode)}, position = ${q(Math.round(c.x) + "x" + Math.round(c.y))}, `
              + `scale = ${c.scale}, transform = ${c.transform}, vrr = ${c.vrr ? 1 : 0}, bitdepth = ${c.tenBit ? 10 : 8}`
        r += `, mirror = ${q(c.mirror)}`   // an empty string clears an earlier mirror
        return r + " })"
    }

    function run(cfgs) {
        // Enable monitors first so a mirror target exists, then the rest.
        const order = [...cfgs].sort((a, b) => (a.disabled ? 1 : 0) - (b.disabled ? 1 : 0))
        Quickshell.execDetached(["hyprctl", "eval", order.map(c => ruleFor(c)).join("; ")])
        refreshTimer.restart()
    }
    Timer { id: refreshTimer; interval: 700; onTriggered: { Hyprland.refreshMonitors(); root.load(false) } }

    function apply() {
        if (confirming || draft.length === 0) return
        previous = live
        run(draft)
        countdown = revertSeconds
        confirming = true
    }

    function keep() {
        confirming = false
        countdown = 0
        save(draft)
        load(true)
    }

    // ---- saving -----------------------------------------------------------------------------
    // One hl.monitor{} line per output. Screens are saved switched on and unmirrored, at their
    // extend position: a saved "off" could leave no screen lit after the other one is unplugged.
    // Lines for outputs that are not connected now are carried over from the old file.

    FileView {
        id: savedFile
        path: Quickshell.env("HOME") + "/.config/hypr/user/monitors.lua"
        printErrors: false
    }

    function save(cfgs) {
        const names = cfgs.map(c => c.name)
        const old = (savedFile.text() ?? "").split("\n").filter(l => {
            const m = l.match(/^hl\.monitor\(\{ output = "([^"]*)"/)
            return m && !names.includes(m[1])
        })
        const rules = cfgs.map(c => ruleFor(Object.assign({}, c, { disabled: false, mirror: "" }, arrangement[c.name] ?? {})))
        savedFile.setText(["-- Written by ledge (Settings > Displays) when a display change is kept.",
                           "-- Edits here are overwritten by the next kept change.",
                           ...old, ...rules].join("\n") + "\n")
    }

    function revert() {
        confirming = false
        countdown = 0
        run(previous)
        loadAfter.restart()
    }
    Timer { id: loadAfter; interval: 900; onTriggered: root.load(true) }

    Timer {
        interval: 1000
        repeat: true
        running: root.confirming
        onTriggered: {
            root.countdown -= 1
            if (root.countdown <= 0) root.revert()
        }
    }
}
