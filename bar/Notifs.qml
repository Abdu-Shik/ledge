pragma Singleton
import Quickshell
import Quickshell.Services.Notifications
import QtQuick

// org.freedesktop.Notifications server. `all` holds every notification that has not
// been dismissed (history); toasts decide for themselves how long to stay visible.
Singleton {
    id: root

    property bool dnd: false
    // Toasts stay silent for manual DND and automatically while a screen is being shared.
    readonly property bool quiet: dnd || Share.active
    // Arrival time (ms since epoch) per notification id; the server does not provide one.
    property var arrived: ({})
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

        onNotification: n => { n.tracked = true; root.arrived[n.id] = Date.now() }
    }
}
