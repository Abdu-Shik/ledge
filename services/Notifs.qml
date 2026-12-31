pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import QtQuick
import qs.config

// org.freedesktop.Notifications server. `all` holds the notifications of this run that have not
// been dismissed; toasts decide for themselves how long to stay visible. `items` adds the ones
// saved by earlier runs (Settings > Notifications > Keep history after restart), as plain objects
// with text only: the app that sent them is no longer listening for actions or replies.
Singleton {
    id: root

    // Do not disturb, kept across restarts in ~/.local/state/ledge/dnd.json.
    property bool dnd: false
    property real dndUntil: 0   // when it ends by itself, ms since epoch; 0 = stays on
    function dndFor(minutes) { dndUntil = Date.now() + minutes * 60000; dnd = true; saveDnd() }
    onDndChanged: { if (!dnd) dndUntil = 0; saveDnd() }
    function saveDnd() { if (dndRead) dndFile.setText(JSON.stringify({ on: dnd, until: dndUntil }) + "\n") }
    property bool dndRead: false
    function readDnd() {
        try {
            const s = JSON.parse(dndFile.text())
            const on = s.on === true && (!(s.until > 0) || s.until > Date.now())
            dndUntil = on && s.until > 0 ? s.until : 0
            dnd = on
        } catch (e) {}   // never saved, or not valid JSON: off
        dndRead = true
    }
    FileView { id: dndFile; path: root.stateDir + "/dnd.json"; blockLoading: true; printErrors: false }
    // Checks the clock instead of counting down, so time asleep counts.
    Timer {
        interval: 5000; repeat: true
        running: root.dnd && root.dndUntil > 0
        onTriggered: if (Date.now() >= root.dndUntil) root.dnd = false
    }

    // Toasts stay silent for manual DND and, unless turned off in Settings › Notifications,
    // automatically while a screen is being shared or a fullscreen window is focused.
    readonly property bool quietForShare: Share.active && Prefs.notifications.silenceWhileSharing
    readonly property bool quietForFullscreen: Fullscreen.active && Prefs.notifications.silenceInFullscreen
    readonly property bool quiet: dnd || quietForShare || quietForFullscreen
    // Arrival time (ms since epoch) per notification id; the server does not provide one.
    // Kept across reloads, like the notifications themselves (keepOnReload).
    // Stored as JSON text: a JS object cannot move to the new engine on reload.
    readonly property var arrived: JSON.parse(persist.arrivedJson)
    PersistentProperties {
        id: persist
        reloadableId: "notifsArrived"
        property string arrivedJson: "{}"
    }
    // When this shell (re)loaded. Notifications older than this were already toasted before the
    // reload and must not pop up again.
    readonly property real loadedAt: Date.now()
    function isNew(n) { return (arrived[n.id] ?? 0) >= loadedAt }
    readonly property var all: server.trackedNotifications

    // Everything not dismissed, newest first.
    readonly property var items: [...all.values].reverse().concat(restored)
    readonly property int count: items.length

    // Stable names for list models, and the items grouped by app (newest app first).
    function key(n) { return n.restored ? n.key : "live:" + n.id }
    readonly property var byKey: {
        const out = {}
        for (const n of items) out[key(n)] = n
        return out
    }
    readonly property var byApp: {
        const out = {}
        for (const n of items) {
            const app = appOf(n)
            if (!out[app]) out[app] = []
            out[app].push(key(n))
        }
        return out
    }
    readonly property var apps: [...new Set(items.map(n => appOf(n)))]
    function appOf(n) { return n.appName || "Unknown" }
    // A row can outlive its notification for a moment; it then shows this empty one.
    readonly property var gone: ({ restored: true, key: "", id: 0, time: 0, appName: "", summary: "", body: "", urgency: 1 })
    function get(k) { return byKey[k] ?? gone }

    // Arrival time, ms since epoch.
    function timeOf(n) { return (n.restored ? n.time : arrived[n.id]) ?? 0 }

    // "now", "5 min", "2 h" or "3 d". Pass a ticking `nowMs` so bindings refresh.
    function ago(n, nowMs) {
        const s = Math.max(0, (nowMs - (timeOf(n) || nowMs)) / 1000)
        if (s < 60) return "now"
        if (s < 3600) return Math.floor(s / 60) + " min"
        if (s < 86400) return Math.floor(s / 3600) + " h"
        return Math.floor(s / 86400) + " d"
    }

    function dismiss(n) {
        if (n.restored) saved = saved.filter(e => e.key !== n.key)
        else n.dismiss()
    }
    function dismissApp(app) {
        const gone = items.filter(n => appOf(n) === app)
        saved = saved.filter(e => appOf(e) !== app)
        for (const n of gone) if (!n.restored) n.dismiss()
    }
    function clearAll() {
        saved = []
        for (const n of [...server.trackedNotifications.values]) n.dismiss()
    }

    // --- History on disk -----------------------------------------------------------------------
    // The newest 100, up to 7 days old, in ~/.local/state/ledge/notifications.json (mode 600: it
    // holds message text). Dismissed ones leave the file too; transient ones are never written.
    readonly property int maxSaved: 100
    readonly property real maxAge: 7 * 24 * 3600 * 1000
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/ledge"
    readonly property bool keep: Prefs.notifications.keepHistory

    // As read at startup. After a hot reload the file also lists notifications that are still
    // live; those are recognised by id and arrival time and left to `all`.
    property var saved: []
    readonly property var restored: saved.filter(e => arrived[e.id] !== e.time)

    Component.onCompleted: {
        readDnd()
        try {
            const oldest = Date.now() - maxAge
            saved = JSON.parse(historyFile.text())
                .filter(e => Number.isFinite(e?.id) && e.time > oldest)
                .map(e => ({ restored: true, key: "saved:" + e.id + ":" + e.time, id: e.id, time: e.time,
                    appName: String(e.appName ?? ""), summary: String(e.summary ?? ""), body: String(e.body ?? ""),
                    urgency: e.urgency ?? 1 }))
        } catch (e) {}   // no history yet, or not valid JSON
    }
    FileView {
        id: historyFile
        path: root.stateDir + "/notifications.json"
        blockLoading: true
        printErrors: false
    }

    onItemsChanged: saveLater.restart()
    onKeepChanged: sync()
    Timer { id: saveLater; interval: 1000; onTriggered: root.sync() }

    property bool syncAgain: false
    function sync() {
        if (writer.running) { syncAgain = true; return }
        const oldest = Date.now() - maxAge
        writer.data = !keep ? "" : JSON.stringify(items
            .filter(n => !n.transient && timeOf(n) > oldest)
            .slice(0, maxSaved)
            .map(n => ({ id: n.id, time: timeOf(n), appName: n.appName, summary: n.summary, body: n.body, urgency: n.urgency })))
        writer.command = ["sh", "-c", keep
            ? 'umask 077; mkdir -p "$1"; f="$1/notifications.json"; cat > "$f.tmp" && mv -f "$f.tmp" "$f"'
            : 'rm -f "$1/notifications.json" "$1/notifications.json.tmp"', "_", stateDir]
        writer.stdinEnabled = true
        writer.running = true
    }
    // The text goes through stdin, so it never shows up in the process list.
    Process {
        id: writer
        property string data: ""
        onStarted: { if (data) write(data); data = ""; stdinEnabled = false }
        onExited: if (root.syncAgain) { root.syncAgain = false; root.sync() }
    }

    NotificationServer {
        id: server
        keepOnReload: true
        actionsSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        imageSupported: true
        persistenceSupported: true
        inlineReplySupported: true

        // Record the arrival first: tracking the notification creates its toast, which reads it.
        // A reload re-emits every kept notification (lastGeneration): those keep their old
        // arrival time, otherwise they would count as new and toast again.
        onNotification: n => {
            if (!n.lastGeneration) {
                const a = Object.assign({}, root.arrived)
                a[n.id] = Date.now()
                persist.arrivedJson = JSON.stringify(a)
            }
            n.tracked = true
        }
    }
}
