pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// How often each app is opened from the launcher or the dock, for ranking launcher search.
// Kept in ~/.local/state/ledge/launches.json as { "<desktop id>": { n, t } }: n = launches, each
// losing half its weight every two weeks, as of time t (ms since epoch).
Singleton {
    id: root

    readonly property string dir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/ledge"
    readonly property real halfLife: 14 * 24 * 3600 * 1000
    // Largest bonus. A name that starts with the query scores about 20 more than one that only
    // contains it, so usage decides between close matches and never beats a clearly better one.
    readonly property real maxBonus: 6

    property var apps: ({})

    function weight(id, now) {
        const a = apps[id]
        return a ? a.n * Math.pow(0.5, Math.max(0, now - a.t) / halfLife) : 0
    }

    // Added to an app's match score: 0 = never opened, 2 after one launch, 4 after three, 6 from seven.
    function bonus(id) { return Math.min(maxBonus, 2 * Math.log2(1 + weight(id, Date.now()))) }

    // Open an app, or one of its desktop actions, and count it.
    function launch(entry, action) {
        (action ?? entry).execute()
        record(entry.id)
    }

    function record(id) {
        if (!id) return
        const now = Date.now(), next = {}
        // Drop apps not opened for months, so the file does not keep uninstalled ones forever.
        for (const k in apps) if (weight(k, now) > 0.01) next[k] = apps[k]
        next[id] = { n: weight(id, now) + 1, t: now }
        apps = next
        Quickshell.execDetached(["mkdir", "-p", dir])
        file.setText(JSON.stringify(next, null, 2) + "\n")
    }

    // Read at once, not in onLoaded: this singleton is created on first use, which can be a launch,
    // and record() would then overwrite the file before its counts were in.
    Component.onCompleted: {
        try {
            const saved = JSON.parse(file.text()), ok = {}
            for (const k in saved)
                if (Number.isFinite(saved[k]?.n) && Number.isFinite(saved[k]?.t)) ok[k] = { n: saved[k].n, t: saved[k].t }
            apps = ok
        } catch (e) {}   // no file yet, or not valid JSON: start empty
    }

    FileView {
        id: file
        path: root.dir + "/launches.json"
        printErrors: false
        blockLoading: true
    }
}
