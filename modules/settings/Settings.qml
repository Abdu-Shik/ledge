import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// Settings window (Displays section). A full-screen overlay on the focused screen with a centred
// panel; click outside or Esc closes it. Open with `qs ipc call popups toggle settings`.
PanelWindow {
    id: win

    readonly property bool wanted: Popups.pinned === "settings"
    readonly property bool focusedHere: (Hyprland.focusedMonitor?.name ?? "") === (screen?.name ?? "")
    readonly property bool shown: wanted && focusedHere

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: shown || fade.running
    mask: Region { item: shown ? scrim : null }
    WlrLayershell.namespace: "ledge-settings"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onShownChanged: if (shown) Displays.load()

    readonly property var cfg: Displays.find(Displays.selected)

    readonly property var modeNames: [
        { id: "extend", label: "Extend" },
        { id: "mirror", label: "Mirror" },
        { id: "external", label: "External only" },
        { id: "builtin", label: "Built-in only" }
    ]
    readonly property var modeHints: ({
        extend: "Drag screens to match their physical position.",
        mirror: "Other screens show this one’s image at its resolution, with black bars if the shape differs.",
        external: "Built-in panel is off.",
        builtin: "External displays are off."
    })
    readonly property var scaleChoices: [1, 1.25, 1.5, 1.6, 1.75, 2]

    function resolutions(c) {
        const seen = {}, out = []
        for (const m of c?.modes ?? []) {
            const k = m.w + "×" + m.h
            if (!seen[k]) { seen[k] = true; out.push({ label: k, w: m.w, h: m.h }) }
        }
        return out.sort((a, b) => b.w * b.h - a.w * a.h)
    }
    function rates(c) {
        return (c?.modes ?? []).filter(m => m.w === c.w && m.h === c.h).map(m => m.hz).sort((a, b) => b - a)
    }
    function hzLabel(hz) { return (Math.abs(hz - Math.round(hz)) < 0.005 ? Math.round(hz) : hz.toFixed(2)) + " Hz" }
    function scaleList(c) {
        const l = [...scaleChoices]
        if (c && l.indexOf(c.scale) < 0) l.push(c.scale)
        return l.sort((a, b) => a - b)
    }


    // Click-outside catcher + dim
    Rectangle {
        id: scrim
        anchors.fill: parent
        color: Qt.rgba(0.02, 0.02, 0.03, 0.55)
        opacity: win.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { id: fade; duration: 160 } }
        TapHandler { onTapped: Popups.close() }
    }

    Rectangle {
        id: panel
        anchors.centerIn: parent
        width: Math.min(1100, parent.width - 80)
        height: Math.min(780, parent.height - 100)
        radius: 18
        color: Theme.surface
        border.width: 1
        border.color: Theme.border
        opacity: win.shown ? 1 : 0
        clip: true
        focus: true
        Keys.onEscapePressed: Popups.close()
        // Swallow taps so they do not reach the scrim.
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // Sidebar
            Rectangle {
                Layout.preferredWidth: 220
                Layout.fillHeight: true
                color: Theme.surface
                topLeftRadius: 18
                bottomLeftRadius: 18

                ColumnLayout {
                    anchors { fill: parent; margins: 10; topMargin: 16 }
                    spacing: 2
                    Text {
                        Layout.leftMargin: 12
                        Layout.bottomMargin: 12
                        text: "Settings"
                        color: Theme.text
                        font { family: Theme.fontNum; pixelSize: Theme.fsTitle; weight: Font.DemiBold }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        radius: 10
                        color: Theme.surface3
                        Text {
                            anchors { verticalCenter: parent.verticalCenter; left: parent.left; leftMargin: 12 }
                            text: "Displays"
                            color: Theme.text
                            font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
            }

            // Page
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 24
                Layout.leftMargin: 28
                Layout.rightMargin: 28
                spacing: 18

                Text {
                    text: "Displays"
                    color: Theme.text
                    font { family: Theme.fontNum; pixelSize: Theme.fsHeading; weight: Font.DemiBold }
                }

                // Mode
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48
                    radius: 12
                    color: Theme.surface2
                    RowLayout {
                        anchors { fill: parent; margins: 4 }
                        spacing: 4
                        Repeater {
                            model: win.modeNames
                            Rectangle {
                                required property var modelData
                                readonly property bool on: Displays.mode === modelData.id
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.fillHeight: true
                                radius: 9
                                color: on ? Theme.track : "transparent"
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: parent.on ? Theme.text : Theme.muted
                                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: parent.on ? Font.DemiBold : Font.Medium }
                                }
                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: Displays.setMode(modelData.id) }
                            }
                        }
                    }
                }

                // Mirror source: which screen the others copy.
                RowLayout {
                    visible: Displays.mode === "mirror" && Displays.draft.length > 1
                    Layout.fillWidth: true
                    spacing: 12
                    Text {
                        text: "Show"
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsLabel }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        radius: 12
                        color: Theme.surface2
                        RowLayout {
                            anchors { fill: parent; margins: 4 }
                            spacing: 4
                            Repeater {
                                model: Displays.draft
                                Rectangle {
                                    required property var modelData
                                    readonly property bool on: Displays.mirrorSource === modelData.name
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    Layout.fillHeight: true
                                    radius: 9
                                    color: on ? Theme.track : (srcHover.hovered ? Theme.surface3 : "transparent")
                                    Text {
                                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                        elide: Text.ElideRight
                                        text: modelData.builtin ? "Built-in" : (modelData.desc || modelData.name)
                                        color: parent.on ? Theme.text : Theme.muted
                                        font { family: Theme.font; pixelSize: Theme.fsBody; weight: parent.on ? Font.DemiBold : Font.Medium }
                                    }
                                    HoverHandler { id: srcHover; cursorShape: Qt.PointingHandCursor }
                                    TapHandler { onTapped: Displays.setMirrorSource(modelData.name) }
                                }
                            }
                        }
                    }
                }

                // Arrangement canvas
                Rectangle {
                    id: canvas
                    Layout.fillWidth: true
                    Layout.preferredHeight: 260
                    radius: 14
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.border
                    clip: true

                    // Fit all drawn screens (logical size) into the canvas; mirrored copies are not drawn.
                    readonly property var rects: Displays.draft.filter(c => c.mirror === "").map(c => {
                        const l = Displays.logical(c)
                        return { c, x: c.x, y: c.y, w: l.w, h: l.h }
                    })
                    readonly property real minX: Math.min(...rects.map(r => r.x))
                    readonly property real minY: Math.min(...rects.map(r => r.y))
                    readonly property real maxX: Math.max(1, ...rects.map(r => r.x + r.w))
                    readonly property real maxY: Math.max(1, ...rects.map(r => r.y + r.h))
                    // Screens may not overlap: a drop on top of another moves to the nearest free spot
                    // against one of its edges (like Windows does).
                    function unoverlap(name, x, y, w, h) {
                        const others = rects.filter(o => o.c.name !== name && !o.c.disabled)
                        const hits = (px, py) => others.some(o => px < o.x + o.w && o.x < px + w && py < o.y + o.h && o.y < py + h)
                        if (!hits(x, y)) return { x, y }
                        // First try the side the dragged screen's centre leans to, measured against the
                        // screen it covers (sizes normalised so wide screens do not favour up/down).
                        const o = others.find(o => x < o.x + o.w && o.x < x + w && y < o.y + o.h && o.y < y + h)
                        const dx = ((x + w / 2) - (o.x + o.w / 2)) / ((o.w + w) / 2)
                        const dy = ((y + h / 2) - (o.y + o.h / 2)) / ((o.h + h) / 2)
                        const lean = Math.abs(dx) >= Math.abs(dy)
                            ? { x: dx < 0 ? o.x - w : o.x + o.w, y }
                            : { x, y: dy < 0 ? o.y - h : o.y + o.h }
                        if (!hits(lean.x, lean.y)) return lean
                        const cands = []
                        for (const o of others) {
                            cands.push({ x: o.x - w, y }, { x: o.x + o.w, y }, { x, y: o.y - h }, { x, y: o.y + o.h })
                        }
                        let best = null, bestD = Infinity
                        for (const c of cands) {
                            if (hits(c.x, c.y)) continue
                            const d = Math.hypot(c.x - x, c.y - y)
                            if (d < bestD) { best = c; bestD = d }
                        }
                        // Nothing fits next to the drop point: put it right of everything.
                        return best ?? { x: Math.max(...others.map(o => o.x + o.w)), y: 0 }
                    }
                    // Screens must also touch: a screen dropped away from all others is pulled back
                    // against the nearest edge, sharing at least 64 px of it so the cursor can cross.
                    function attach(name, x, y, w, h) {
                        const others = rects.filter(o => o.c.name !== name && !o.c.disabled)
                        if (others.length === 0) return { x, y }
                        const hits = (px, py) => others.some(o => px < o.x + o.w && o.x < px + w && py < o.y + o.h && o.y < py + h)
                        const shares = (a0, a1, b0, b1) => Math.min(a1, b1) - Math.max(a0, b0) > 0
                        const touches = (px, py) => others.some(o =>
                            ((Math.abs(px - (o.x + o.w)) < 0.5 || Math.abs(px + w - o.x) < 0.5) && shares(py, py + h, o.y, o.y + o.h))
                            || ((Math.abs(py - (o.y + o.h)) < 0.5 || Math.abs(py + h - o.y) < 0.5) && shares(px, px + w, o.x, o.x + o.w)))
                        if (touches(x, y)) return { x, y }
                        const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v))
                        let best = null, bestD = Infinity
                        for (const o of others) {
                            const my = Math.min(64, h, o.h), mx = Math.min(64, w, o.w)
                            const cy = clamp(y, o.y - h + my, o.y + o.h - my)
                            const cx = clamp(x, o.x - w + mx, o.x + o.w - mx)
                            for (const c of [{ x: o.x - w, y: cy }, { x: o.x + o.w, y: cy }, { x: cx, y: o.y - h }, { x: cx, y: o.y + o.h }]) {
                                if (hits(c.x, c.y)) continue
                                const d = Math.hypot(c.x - x, c.y - y)
                                if (d < bestD) { best = c; bestD = d }
                            }
                        }
                        return best ?? { x, y }
                    }
                    readonly property real f: Math.min((width - 120) / (maxX - minX), (height - 80) / (maxY - minY), 0.2)
                    readonly property real ox: (width - (maxX - minX) * f) / 2
                    readonly property real oy: (height - (maxY - minY) * f) / 2 - 8

                    Repeater {
                        model: canvas.rects

                        Rectangle {
                            id: mon
                            required property var modelData
                            readonly property var c: modelData.c
                            readonly property bool sel: Displays.selected === c.name

                            width: modelData.w * canvas.f
                            height: modelData.h * canvas.f
                            radius: 10
                            color: c.disabled ? Theme.surface : Theme.surface3
                            border.width: 2
                            border.color: sel ? Theme.accent : Theme.dim
                            opacity: c.disabled ? 0.6 : 1
                            // Mirrored screens sit exactly under their source; only the source is drawn.
                            visible: c.mirror === ""
                            readonly property var copies: Displays.draft.filter(o => o.mirror === c.name).map(o => o.name)

                            Binding on x { when: !drag.drag.active; value: canvas.ox + (modelData.x - canvas.minX) * canvas.f }
                            Binding on y { when: !drag.drag.active; value: canvas.oy + (modelData.y - canvas.minY) * canvas.f }

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 4
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: mon.c.name
                                    color: Theme.text
                                    font { family: Theme.fontNum; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: mon.c.disabled ? "Off"
                                        : mon.copies.length > 0 ? "Also on " + mon.copies.join(", ")
                                        : mon.c.w + "×" + mon.c.h + " · " + win.hzLabel(mon.c.hz) + " · ×" + mon.c.scale
                                    color: Theme.muted
                                    font { family: Theme.font; pixelSize: Theme.fsCaption }
                                }
                            }

                            MouseArea {
                                id: drag
                                anchors.fill: parent
                                cursorShape: drag.target ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor
                                drag.target: Displays.mode === "extend" ? mon : null
                                drag.threshold: 4
                                onPressed: Displays.selected = mon.c.name
                                onReleased: {
                                    if (!drag.drag.active) return
                                    // Back to logical coordinates, then snap edges to neighbours within 24 px.
                                    let lx = (mon.x - canvas.ox) / canvas.f + canvas.minX
                                    let ly = (mon.y - canvas.oy) / canvas.f + canvas.minY
                                    for (const o of canvas.rects) {
                                        if (o.c.name === mon.c.name) continue
                                        const w = mon.modelData.w, h = mon.modelData.h
                                        if (Math.abs(lx - (o.x + o.w)) < 24) lx = o.x + o.w
                                        else if (Math.abs(lx + w - o.x) < 24) lx = o.x - w
                                        if (Math.abs(ly - o.y) < 24) ly = o.y
                                        else if (Math.abs(ly + h - (o.y + o.h)) < 24) ly = o.y + o.h - h
                                    }
                                    const free = canvas.unoverlap(mon.c.name, lx, ly, mon.modelData.w, mon.modelData.h)
                                    const p = canvas.attach(mon.c.name, free.x, free.y, mon.modelData.w, mon.modelData.h)
                                    Displays.edit(mon.c.name, { x: Math.round(p.x), y: Math.round(p.y) })
                                }
                            }
                        }
                    }

                    Text {
                        anchors { left: parent.left; bottom: parent.bottom; leftMargin: 14; bottomMargin: 10 }
                        text: win.modeHints[Displays.mode] ?? ""
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsBody }
                    }
                }

                // Selected display
                ColumnLayout {
                    visible: win.cfg !== null
                    Layout.fillWidth: true
                    spacing: 14
                    // Same reason as the dropdown row: an open list must also cover the footer.
                    z: selects.z
                    opacity: win.cfg?.disabled ? 0.5 : 1
                    enabled: !(win.cfg?.disabled ?? false)

                    RowLayout {
                        spacing: 10
                        Text {
                            text: win.cfg?.name ?? ""
                            color: Theme.text
                            font { family: Theme.font; pixelSize: Theme.fsLead; weight: Font.DemiBold }
                        }
                        Text {
                            text: (win.cfg?.builtin ? "Built-in" : "External") + (win.cfg?.desc ? " · " + win.cfg.desc : "")
                            color: Theme.muted
                            font { family: Theme.font; pixelSize: Theme.fsBody }
                        }
                    }

                    RowLayout {
                        id: selects
                        Layout.fillWidth: true
                        spacing: 12
                        // z only orders siblings: lift the whole row over the toggles below while a
                        // dropdown is open, not just the Select inside it.
                        z: resSel.open || rateSel.open || scaleSel.open || rotSel.open ? 100 : 0

                        Select {
                            id: resSel
                            label: "Resolution"
                            readonly property var list: win.resolutions(win.cfg)
                            options: list.map(r => r.label)
                            index: list.findIndex(r => r.w === win.cfg?.w && r.h === win.cfg?.h)
                            onPicked: i => {
                                const r = list[i]
                                // Keep the closest refresh rate that exists at the new resolution.
                                const modes = win.cfg.modes.filter(m => m.w === r.w && m.h === r.h)
                                const best = modes.sort((a, b) => Math.abs(a.hz - win.cfg.hz) - Math.abs(b.hz - win.cfg.hz))[0]
                                Displays.edit(win.cfg.name, { w: r.w, h: r.h, hz: best?.hz ?? win.cfg.hz })
                            }
                        }
                        Select {
                            id: rateSel
                            label: "Refresh rate"
                            readonly property var list: win.rates(win.cfg)
                            options: list.map(h => win.hzLabel(h))
                            index: list.findIndex(h => Math.abs(h - (win.cfg?.hz ?? 0)) < 0.01)
                            onPicked: i => Displays.edit(win.cfg.name, { hz: list[i] })
                        }
                        Select {
                            id: scaleSel
                            label: "Scale"
                            readonly property var list: win.scaleList(win.cfg)
                            options: list.map(s => "×" + s)
                            index: list.indexOf(win.cfg?.scale)
                            onPicked: i => Displays.edit(win.cfg.name, { scale: list[i] })
                        }
                        Select {
                            id: rotSel
                            label: "Rotation"
                            options: ["Normal", "90°", "180°", "270°"]
                            index: win.cfg?.transform ?? 0
                            onPicked: i => Displays.edit(win.cfg.name, { transform: i })
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Repeater {
                            model: [
                                { key: "vrr", label: "Variable refresh (VRR)" },
                                { key: "tenBit", label: "10-bit color" }
                            ]
                            Rectangle {
                                required property var modelData
                                readonly property bool on: win.cfg ? win.cfg[modelData.key] : false
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.preferredHeight: 48
                                radius: 12
                                color: Theme.surface2
                                RowLayout {
                                    anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.label
                                        color: Theme.text
                                        font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.Medium }
                                    }
                                    Rectangle {
                                        Layout.preferredWidth: 36
                                        Layout.preferredHeight: 20
                                        radius: 10
                                        color: parent.parent.on ? Theme.accent : Theme.dim
                                        Rectangle {
                                            y: 2
                                            x: parent.parent.parent.on ? parent.width - width - 2 : 2
                                            width: 16
                                            height: 16
                                            radius: 8
                                            color: parent.parent.parent.on ? Theme.bg : Theme.textSoft
                                            Behavior on x { NumberAnimation { duration: 120 } }
                                        }
                                    }
                                }
                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: Displays.edit(win.cfg.name, { [modelData.key]: !parent.on }) }
                            }
                        }
                        Item { Layout.fillWidth: true; Layout.preferredWidth: 1 }
                    }

                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: "Changes last until Hyprland restarts; they are not saved to your config."
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsBody }
                    }
                }

                Item { Layout.fillHeight: true }

                // Footer
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        Layout.preferredHeight: 40
                        Layout.preferredWidth: 78
                        radius: 10
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.border
                        Text { anchors.centerIn: parent; text: "Reset"; color: Theme.text; font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.Medium } }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: Displays.load() }
                    }
                    Rectangle {
                        Layout.preferredHeight: 40
                        Layout.preferredWidth: 84
                        radius: 10
                        color: Theme.accent
                        Text { anchors.centerIn: parent; text: "Apply"; color: Theme.accentInk; font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold } }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: Displays.apply() }
                    }
                }
            }
        }

        // "Keep these settings?" with automatic revert
        Rectangle {
            anchors.fill: parent
            visible: Displays.confirming
            color: Qt.rgba(0.02, 0.02, 0.03, 0.6)
            TapHandler {}

            Rectangle {
                anchors.centerIn: parent
                width: 420
                height: dialogCol.implicitHeight + 48
                radius: 18
                color: Theme.surface2
                border.width: 1
                border.color: Theme.border

                ColumnLayout {
                    id: dialogCol
                    anchors { fill: parent; margins: 24 }
                    spacing: 14
                    Text {
                        text: "Keep these display settings?"
                        color: Theme.text
                        font { family: Theme.fontNum; pixelSize: Theme.fsTitle; weight: Font.DemiBold }
                    }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        textFormat: Text.RichText
                        text: "Reverting to the previous settings in <b><font color='" + Theme.accent + "'>" + Displays.countdown
                              + " s</font></b>. If the screen went black, wait — nothing to press."
                        color: Theme.textSoft
                        font { family: Theme.font; pixelSize: Theme.fsLabel }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 4
                        radius: 2
                        color: Theme.track
                        Rectangle {
                            width: parent.width * Displays.countdown / Displays.revertSeconds
                            height: parent.height
                            radius: 2
                            color: Theme.accent
                            Behavior on width { NumberAnimation { duration: 900 } }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Item { Layout.fillWidth: true }
                        Rectangle {
                            Layout.preferredHeight: 40
                            Layout.preferredWidth: 80
                            radius: 10
                            color: "transparent"
                            border.width: 1
                            border.color: Theme.border
                            Text { anchors.centerIn: parent; text: "Revert"; color: Theme.text; font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.Medium } }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: Displays.revert() }
                        }
                        Rectangle {
                            Layout.preferredHeight: 40
                            Layout.preferredWidth: 120
                            radius: 10
                            color: Theme.accent
                            Text { anchors.centerIn: parent; text: "Keep changes"; color: Theme.accentInk; font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold } }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: Displays.keep() }
                        }
                    }
                }
            }
        }
    }
}
