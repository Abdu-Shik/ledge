pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// User preferences set in the Settings window, saved to ~/.config/ledge/settings.json.
// Read them as Prefs.<section>.<key> (Prefs.island.openOnHover); assigning one saves the file.
// Editing the file by hand applies on save. Defaults match the shell's built-in behaviour, so a
// missing or partial file changes nothing. LEDGE_PREFS=<path> uses another file (dev).
Singleton {
    id: root

    readonly property string dir: Quickshell.env("HOME") + "/.config/ledge"
    readonly property string path: Quickshell.env("LEDGE_PREFS") || dir + "/settings.json"

    // False until the file has been read (it loads asynchronously; values are defaults until then).
    property bool loaded: false

    readonly property alias appearance: adapter.appearance
    readonly property alias island: adapter.island
    readonly property alias bar: adapter.bar
    readonly property alias launcher: adapter.launcher
    readonly property alias notifications: adapter.notifications
    readonly property alias capture: adapter.capture
    readonly property alias lock: adapter.lock
    readonly property alias power: adapter.power
    readonly property alias nightLight: adapter.nightLight
    readonly property alias network: adapter.network
    readonly property alias bluetooth: adapter.bluetooth

    readonly property var sections: ["appearance", "island", "bar", "launcher", "notifications", "capture", "lock", "power", "nightLight", "network", "bluetooth"]

    // JsonAdapter leaves a key that is missing from the file at whatever value it had (a new
    // setting, or one deleted by hand), not at its declared default. So the defaults are copied
    // before the file is first read, and any key the file lacks gets its default back. The file is
    // written once at the end: a write per key would reload the half-filled file in between.
    property var defaults: ({})
    function snapshotDefaults() {
        const d = {}
        for (const name of sections) {
            const obj = adapter[name], out = {}
            for (const k in obj) {
                const v = obj[k]
                if (k !== "objectName" && ["boolean", "number", "string"].includes(typeof v)) out[k] = v
            }
            d[name] = out
        }
        defaults = d
    }
    property bool filling: false
    function fillMissing() {
        let raw = {}
        try { raw = JSON.parse(file.text()) ?? {} } catch (e) { return }
        let missing = false
        filling = true
        for (const name of sections) {
            const have = raw[name] ?? {}
            for (const k in defaults[name]) {
                if (k in have) continue
                adapter[name][k] = defaults[name][k]
                missing = true
            }
        }
        filling = false
        if (missing) file.writeAdapter()
    }

    // Settings › About › Reset: every setting back to its default, written in one go.
    function resetAll() {
        filling = true
        for (const name of sections)
            for (const k in defaults[name]) adapter[name][k] = defaults[name][k]
        filling = false
        file.writeAdapter()
    }

    // The greeter runs as another user and reads its own copy of the login settings. Written when
    // its state dir is writable (the greeter is installed); otherwise skipped.
    function syncGreeter() {
        if (!loaded) return
        Quickshell.execDetached(["sh", "-c", 'd=/var/lib/ledge-greeter; [ -w "$d" ] || exit 0; printf "%s\\n" "$1" > "$d/settings.json.tmp" && mv -f "$d/settings.json.tmp" "$d/settings.json"',
            "_", JSON.stringify({ rememberUser: lock.rememberUser, rememberSession: lock.rememberSession })])
    }
    onLoadedChanged: syncGreeter()
    Connections {
        target: root.lock
        function onRememberUserChanged() { root.syncGreeter() }
        function onRememberSessionChanged() { root.syncGreeter() }
    }

    Component.onCompleted: {
        snapshotDefaults()
        file.path = Qt.binding(() => root.path)
    }

    FileView {
        id: file
        // Set once the defaults are copied (Component.onCompleted).
        path: ""
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            root.fillMissing()
            root.loaded = true
        }
        // A setting changed in the shell: write it out.
        onAdapterUpdated: if (!root.filling) writeAdapter()
        onLoadFailed: err => {
            root.loaded = true
            if (err !== FileViewError.FileNotFound) return
            Quickshell.execDetached(["mkdir", "-p", root.dir])
            writeAdapter()
        }

        JsonAdapter {
            id: adapter

            property JsonObject appearance: JsonObject {
                // "wallpaper": accent from the wallpaper (matugen); "fixed": `accent` below.
                property string accentSource: "wallpaper"
                property string accent: "#a7d9a1"
                // "raised": tiles get the top highlight and gradient; "flat": plain fill.
                property string tileDepth: "raised"
                // "system": follow the desktop setting; "always": no animations.
                property string reduceMotion: "system"
                // Settings › Appearance › Cursor (theme/cursor/cursor.py): "palette" / "inverted"
                // follow the palette; classic, ice, amber, graphite, rose, sky, mint, lavender are fixed.
                property string cursorStyle: "palette"
                property int cursorSize: 24
            }

            property JsonObject island: JsonObject {
                property bool openOnHover: true
                property int openDelay: 0 // ms the pointer rests before the island opens
                property bool performanceTab: true
                property bool wallpapersTab: true
                property bool weather: true
                // Closed notch
                property bool date: true
                property bool audioBars: true
                property bool charging: true
                property int holdTime: 1500 // ms an indicator stays after it stops; 0 = off
            }

            property JsonObject bar: JsonObject {
                // Left pill
                property bool workspaces: true
                property int workspaceCount: 5
                property string workspaceStyle: "dots" // "dots" | "numbers"
                property bool workspacePreview: true   // hover opens the thumbnails
                // Right pill
                property bool keyboardLayout: true
                property bool wifi: true
                property bool bluetooth: true
                property bool volume: true
                property bool batteryPercent: true
                property bool statusHover: true        // hover opens quick settings
            }

            property JsonObject launcher: JsonObject {
                // Edges
                property bool edgeLeft: true            // launcher drawer
                property bool edgeRight: true           // notification drawer
                property bool edgeBottom: true          // dock
                property int edgeDwell: 150             // ms on the edge before it opens
                property bool ignoreEdgesInFullscreen: true
                // Launcher search
                property bool searchApps: true
                property bool searchFiles: true
                property bool calculator: true
                property bool clipboard: true
                property string appView: "grid"         // All apps section: "grid" | "list"
                // Dock
                property bool runningDots: true
                property string dockSize: "medium"      // "small" | "medium" | "large"
            }

            property JsonObject notifications: JsonObject {
                property bool silenceWhileSharing: true
                property bool silenceInFullscreen: true
                property int toastTimeout: 6000 // ms, normal toasts only
                property int maxToasts: 4
                property bool pauseOnHover: true
                property bool keepHistory: true // on disk, for the drawer after a restart
            }

            property JsonObject capture: JsonObject {
                property bool closeIsland: true
                property bool includeCursor: false
                property string screenshotDir: "~/Pictures/Screenshots"
                // "none" | "system" | "mic" (the recordSound keybind always records system sound)
                property string recordingSound: "none"
                property string recordingDir: "~/Videos/Recordings"
            }

            property JsonObject lock: JsonObject {
                property string blur: "medium"   // lockscreen wallpaper blur: "light" | "medium" | "strong"
                property bool media: true
                property bool weather: true       // also skips the wttr.in request
                property bool notifications: true // app names and counts only
                // Login greeter (copied to /var/lib/ledge-greeter/settings.json)
                property bool rememberUser: true
                property bool rememberSession: true
            }

            property JsonObject power: JsonObject {
                property bool confirmLogout: true
                property bool confirmRestart: true
                property bool confirmShutdown: true
                property int countdown: 10 // s
                property bool lockBeforeSuspend: true
                // Minutes of idle before locking; -1 = built-in chain (shorter on battery), 0 = never.
                property int idleLock: -1
                // Same values for the other idle steps, on mains power (ac) and on battery (bat).
                property int acDim: -1
                property int acOff: -1
                property int acSuspend: -1
                property int batDim: -1
                property int batOff: -1
                property int batSuspend: -1
            }

            property JsonObject nightLight: JsonObject {
                property int temperature: 4500 // K, lower = warmer
                property bool schedule: false
                property int from: 1200 // minutes after midnight
                property int to: 420
            }

            property JsonObject network: JsonObject {
                property bool notifyDrop: true // one toast when the connection drops, not per retry
            }

            property JsonObject bluetooth: JsonObject {
                property bool batteryInBar: true       // lowest connected-device battery in the right pill
                property bool reconnectOnWake: true    // reconnect devices that were connected before sleep
                property bool audioToHeadphones: true  // make a Bluetooth audio device the default sink on connect
            }
        }
    }
}
