pragma Singleton
import Quickshell
import Quickshell.Services.Notifications
import QtQuick
import qs.config

// org.freedesktop.Notifications server. `all` holds every notification that has not
// been dismissed (history); toasts decide for themselves how long to stay visible.
Singleton {
    id: root

    property bool dnd: false
    // Toasts stay silent for manual DND and, unless turned off in Settings › Notifications,
    // automatically while a screen is being shared.
    readonly property bool quietForShare: Share.active && Prefs.notifications.silenceWhileSharing
    readonly property bool quiet: dnd || quietForShare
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
    readonly property int count: server.trackedNotifications.values.length

    // "now", "5 min", "2 h" or "3 d". Pass a ticking `nowMs` so bindings refresh.
    function ago(n, nowMs) {
        const s = Math.max(0, (nowMs - (arrived[n.id] ?? nowMs)) / 1000)
        if (s < 60) return "now"
        if (s < 3600) return Math.floor(s / 60) + " min"
        if (s < 86400) return Math.floor(s / 3600) + " h"
        return Math.floor(s / 86400) + " d"
    }

    function clearAll() {
        for (const n of [...server.trackedNotifications.values]) n.dismiss()
    }

    NotificationServer {
        id: server
        keepOnReload: true
        actionsSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        imageSupported: true
        persistenceSupported: true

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
