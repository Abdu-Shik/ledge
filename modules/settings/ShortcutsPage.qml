import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import qs.config

// Settings › Shortcuts: which keys run each ledge action. Hyprland owns the bindings, so this page
// only shows them. `hyprctl binds` lists Lua binds as bare function pointers, so the keys come from
// the config itself: ledge-keybinds.lua says which variable or key each action is bound to, and
// variables.lua holds the variables' values. Both are watched, so edits show without a restart.
SettingsPage {
    id: page

    title: "Shortcuts"
    description: "Actions you can bind to keys. Hyprland owns the binding; these run shell actions over IPC."

    readonly property string hyprDir: Quickshell.env("HOME") + "/.config/hypr"
    readonly property string bindsPath: hyprDir + "/hyprland/ledge-keybinds.lua"

    property string varsText: ""
    property string bindsText: ""
    property bool bindsMissing: false

    FileView {
        path: page.hyprDir + "/variables.lua"
        printErrors: false
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: page.varsText = text()
    }
    FileView {
        path: page.bindsPath
        printErrors: false
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { page.bindsText = text(); page.bindsMissing = false }
        onLoadFailed: page.bindsMissing = true
    }

    // Lua with the comments taken out ("--" to the end of the line), so commented-out binds
    // ("--   bind("SUPER + I", "settings")") do not count.
    function stripComments(src) { return src.replace(/--.*$/gm, "") }

    // variables.lua: kbName = "KEYS" or kbName = { "KEYS", "KEYS" } → { kbName: ["KEYS", …] }
    readonly property var vars: {
        const out = {}
        const re = /^\s*(kb\w+)\s*=\s*(\{[^}]*\}|"[^"]*")/gm
        const src = stripComments(varsText)
        let m
        while ((m = re.exec(src)) !== null)
            out[m[1]] = (m[2].match(/"[^"]*"/g) ?? []).map(s => s.slice(1, -1)).filter(s => s.trim() !== "")
        return out
    }

    // An argument of bind(): vars.kbX, a "literal", or a { … } table of either.
    function resolve(arg) {
        const keys = []
        const re = /vars\.(kb\w+)|"([^"]*)"/g
        let m
        while ((m = re.exec(arg)) !== null) {
            if (m[1]) keys.push(...(vars[m[1]] ?? []))
            else if (m[2].trim() !== "") keys.push(m[2])
        }
        return keys
    }

    // ledge-keybinds.lua → { actionName: ["KEYS", …] }
    readonly property var binds: {
        const out = {}
        const src = stripComments(bindsText)
        const re = /\bbind\(\s*(\{[^}]*\}|vars\.\w+|"[^"]*")\s*,\s*"(\w+)"/g
        let m
        while ((m = re.exec(src)) !== null)
            out[m[2]] = (out[m[2]] ?? []).concat(resolve(m[1]))
        // The launcher is bound on key release through IPC, not through bind().
        const l = src.match(/flatten\(\s*(vars\.\w+)\s*\)[\s\S]*?toggle launcher/)
        if (l) out.launcher = (out.launcher ?? []).concat(resolve(l[1]))
        return out
    }

    readonly property var keyNames: ({
        SUPER: "Super", CTRL: "Ctrl", CONTROL: "Ctrl", ALT: "Alt", SHIFT: "Shift",
        Print: "Print", Space: "Space", Delete: "Delete", Backspace: "Backspace", Escape: "Esc",
        Equal: "=", Minus: "−", Comma: ",", Period: ".", TAB: "Tab", Tab: "Tab",
        XF86AudioPlay: "Play", XF86AudioPause: "Pause", XF86AudioNext: "Next", XF86AudioPrev: "Previous",
        XF86AudioStop: "Stop", XF86MonBrightnessUp: "Brightness up", XF86MonBrightnessDown: "Brightness down"
    })
    // "SUPER + SHIFT + S" → ["Super", "Shift", "S"]. "SUPER + SUPER_L" is a tap of Super alone.
    function keycaps(combo) {
        let parts = combo.split("+").map(s => s.trim()).filter(s => s !== "")
        if (parts.length > 1 && /^SUPER_[LR]$/.test(parts[parts.length - 1]) && parts.includes("SUPER"))
            parts = parts.slice(0, -1)
        return parts.map(p => keyNames[p] ?? (p.length === 1 ? p.toUpperCase() : p))
    }

    readonly property var groups: [
        { title: "Shell", rows: [
            { name: "launcher", label: "Launcher", desc: "Tap Super alone." },
            { name: "status", label: "Quick settings and power", desc: "" },
            { name: "notifications", label: "Notification drawer", desc: "" },
            { name: "dock", label: "Dock", desc: "" },
            { name: "island", label: "Open island", desc: "" },
            { name: "workspaces", label: "Workspaces popup", desc: "" },
            { name: "settings", label: "Settings", desc: "Opens the section shown last." },
            { name: "displays", label: "Displays", desc: "" },
            { name: "overviewNext", label: "Window switcher", desc: "Next window; Alt+Tab stays with Hyprland unless rebound." },
            { name: "closeAll", label: "Close popups", desc: "" }
        ] },
        { title: "Session and notifications", rows: [
            { name: "lock", label: "Lock screen", desc: "" },
            { name: "clearNotifs", label: "Clear notifications", desc: "" },
            { name: "dnd", label: "Do not disturb", desc: "" }
        ] },
        { title: "Capture", rows: [
            { name: "screenshot", label: "Screenshot, choose area", desc: "" },
            { name: "screenshotWindow", label: "Screenshot, active window", desc: "" },
            { name: "screenshotScreen", label: "Screenshot, whole screen", desc: "" },
            { name: "record", label: "Record screen", desc: "Start or stop a recording." },
            { name: "recordSound", label: "Record with sound", desc: "Always records system sound." },
            { name: "recordRegion", label: "Record an area", desc: "" },
            { name: "colorPicker", label: "Colour picker", desc: "" }
        ] },
        { title: "Media and brightness", rows: [
            { name: "mediaToggle", label: "Play or pause", desc: "" },
            { name: "mediaNext", label: "Next track", desc: "" },
            { name: "mediaPrev", label: "Previous track", desc: "" },
            { name: "mediaStop", label: "Stop playback", desc: "" },
            { name: "brightnessUp", label: "Brightness up", desc: "" },
            { name: "brightnessDown", label: "Brightness down", desc: "" }
        ] }
    ]

    SettingRow {
        label: "Bindings file"
        description: page.bindsMissing
            ? "~/.config/hypr/hyprland/ledge-keybinds.lua is missing, so no ledge keys are bound. dist/switch-shell.sh ledge installs it."
            : "~/.config/hypr/hyprland/ledge-keybinds.lua, keys from variables.lua. Edit them there; this page follows."
        PillButton {
            visible: !page.bindsMissing
            text: "Open"
            onActivated: Quickshell.execDetached(["xdg-open", page.bindsPath])
        }
    }

    Repeater {
        model: page.groups

        ColumnLayout {
            id: group
            required property var modelData
            Layout.fillWidth: true
            spacing: 8

            SettingHeading { text: group.modelData.title }

            Repeater {
                model: group.modelData.rows

                SettingRow {
                    id: row
                    required property var modelData
                    readonly property var combos: page.binds[modelData.name] ?? []

                    label: modelData.label
                    description: combos.length > 0 ? modelData.desc
                        : "Not bound. Add  bind(\"KEYS\", \"" + modelData.name + "\")  to ledge-keybinds.lua."

                    // One run of keycaps per combo, "or" between them.
                    Repeater {
                        model: row.combos.length > 0 ? row.combos : [""]

                        RowLayout {
                            id: combo
                            required property var modelData
                            required property int index
                            spacing: 4

                            Text {
                                visible: combo.index > 0
                                Layout.rightMargin: 4
                                text: "or"
                                color: Theme.muted
                                font { family: Theme.font; pixelSize: Theme.fsBody }
                            }
                            Repeater {
                                model: combo.modelData === "" ? ["Not set"] : page.keycaps(combo.modelData)

                                Rectangle {
                                    required property string modelData
                                    implicitWidth: Math.max(26, cap.implicitWidth + 14)
                                    implicitHeight: 26
                                    radius: 7
                                    color: Theme.surface3
                                    border { width: 1; color: Theme.border }

                                    Text {
                                        id: cap
                                        anchors.centerIn: parent
                                        text: parent.modelData
                                        color: parent.modelData === "Not set" ? Theme.muted : Theme.textSoft
                                        font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.Medium }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
