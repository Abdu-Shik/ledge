pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Pinned apps shared by the launcher grid and the dock, and the launcher's full app list.
// The pinned list is a JSON array of desktop-entry ids in ~/.config/ledge/pinned.json, changed by
// pin() / unpin() / move() (right-click menus). Ids that are not installed are kept but not shown.
Singleton {
    id: root

    readonly property string dir: Quickshell.env("HOME") + "/.config/ledge"

    // First run, no file yet: each slot lists ids in order of preference; the first installed wins.
    readonly property var defaultSlots: [
        ["firefox", "chromium"],
        ["kitty", "foot"],
        ["org.gnome.Nautilus", "thunar", "nemo"],
        ["code-oss", "code"],
        ["com.obsproject.Studio"],
        ["mpv"],
        ["gnome-control-center", "xfce4-settings-manager"],
        ["org.telegram.desktop"]
    ]

    property var pinnedIds: []

    readonly property var pinned: {
        DesktopEntries.applications.values.length   // re-evaluate when the app list changes
        const out = []
        for (const id of pinnedIds) {
            const e = DesktopEntries.byId(id)
            if (e) out.push(e)
        }
        return out
    }

    // Every app the launcher lists under All apps: visible desktop entries, sorted by name.
    readonly property var all: DesktopEntries.applications.values
        .filter(e => !e.noDisplay)
        .sort((a, b) => a.name.localeCompare(b.name, undefined, { sensitivity: "base" }))

    // The dock shows the first seven.
    readonly property var dock: pinned.slice(0, 7)

    function isPinned(id) { return pinnedIds.indexOf(id) >= 0 }

    function pin(id) {
        if (!id || isPinned(id)) return
        save(pinnedIds.concat([id]))
    }

    function unpin(id) {
        if (!isPinned(id)) return
        save(pinnedIds.filter(x => x !== id))
    }

    // Move a pinned app by `delta` places among the installed ones (-1 = left / earlier).
    function move(id, delta) {
        const shown = pinned.map(e => e.id)
        const from = shown.indexOf(id), to = from + delta
        if (from < 0 || to < 0 || to >= shown.length) return
        const ids = pinnedIds.slice()
        const a = ids.indexOf(id), b = ids.indexOf(shown[to])
        ids[a] = shown[to]
        ids[b] = id
        save(ids)
    }

    function save(ids) {
        pinnedIds = ids
        Quickshell.execDetached(["mkdir", "-p", dir])
        file.setText(JSON.stringify(ids, null, 2) + "\n")
    }

    function defaults() {
        const out = []
        for (const slot of defaultSlots) {
            for (const id of slot) {
                if (DesktopEntries.byId(id)) { out.push(id); break }
            }
        }
        return out
    }

    FileView {
        id: file
        path: root.dir + "/pinned.json"
        printErrors: false
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const ids = JSON.parse(text())
                if (Array.isArray(ids)) root.pinnedIds = ids.filter(x => typeof x === "string")
            } catch (e) {}
        }
        onLoadFailed: { root.needDefaults = true; root.seed() }
    }

    // No file yet: write the defaults once the desktop entries are known (they load after startup,
    // and an empty list must not be saved before that).
    property bool needDefaults: false
    function seed() {
        if (!needDefaults || DesktopEntries.applications.values.length === 0) return
        needDefaults = false
        save(defaults())
    }
    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { root.seed() }
    }
}
