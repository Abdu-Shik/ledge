pragma Singleton
import Quickshell
import Quickshell.Services.Notifications
import QtQuick

// org.freedesktop.Notifications server. `all` holds every notification that has not
// been dismissed (history); toasts decide for themselves how long to stay visible.
Singleton {
    id: root

    property bool dnd: false
    readonly property var all: server.trackedNotifications
    readonly property int count: server.trackedNotifications.values.length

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

        onNotification: n => { n.tracked = true }
    }
}
