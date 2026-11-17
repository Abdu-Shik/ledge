import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts

// Bottom edge drawer: pinned apps + running windows. Hover the bottom edge (or
// `qs ipc call popups toggle dock`) to raise it. Click focuses a window, or launches a pinned app.
PanelWindow {
    id: win

    // Desktop entry ids (without .desktop) shown even when not running.
    property var pinned: ["foot"]

    readonly property real dockHeight: 72
    readonly property real stripHeight: 4
    property bool hovered: false
    readonly property bool shown: hovered || Popups.pinned === "dock"

    // One item per app: pinned first, then other running apps. Windows grouped by appId.
    readonly property var items: {
        const lower = s => (s || "").toLowerCase()
        const byApp = {}
        for (const t of ToplevelManager.toplevels.values) {
            const k = lower(t.appId)
            if (!byApp[k]) byApp[k] = []
            byApp[k].push(t)
        }
        const out = []
        for (const id of pinned) {
            const k = lower(id)
            out.push({ id, entry: DesktopEntries.heuristicLookup(id), windows: byApp[k] || [] })
            delete byApp[k]
        }
        for (const k of Object.keys(byApp))
            out.push({ id: k, entry: DesktopEntries.heuristicLookup(k), windows: byApp[k] })
        return out
    }

    anchors { bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    implicitHeight: dockHeight + 40   // room above the pill for hover labels
    mask: Region { item: shown ? pill : strip }
    WlrLayershell.namespace: "myde-dock"

    Item {
        id: strip
        // Spans the middle of the bottom edge (420 px in from each side on a 1440 px screen).
        height: win.stripHeight
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right; leftMargin: 420; rightMargin: 420 }
        HoverHandler { onHoveredChanged: if (hovered) { closeTimer.stop(); win.hovered = true } }
    }

    Rectangle {
        id: pill
        width: Math.max(480, row.implicitWidth + 28)
        height: win.dockHeight
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
        anchors.bottomMargin: win.shown ? 0 : -height
        visible: anchors.bottomMargin > -height + 1
        color: Theme.bg
        topLeftRadius: Theme.drawerRadius
        topRightRadius: Theme.drawerRadius
        Behavior on anchors.bottomMargin { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        // Concave fillets where the dock meets the bottom edge.
        Ear { corner: "bottomRight"; anchors { right: parent.left; bottom: parent.bottom } }
        Ear { corner: "bottomLeft"; anchors { left: parent.right; bottom: parent.bottom } }

        HoverHandler {
            onHoveredChanged: {
                if (hovered) { closeTimer.stop(); win.hovered = true }
                else closeTimer.restart()
            }
        }
        Timer { id: closeTimer; interval: 0; onTriggered: win.hovered = false }

        RowLayout {
            id: row
            anchors { centerIn: parent; verticalCenterOffset: -2 }
            spacing: 8

            Repeater {
                model: win.items

                Item {
                    id: app
                    required property var modelData
                    readonly property var windows: modelData.windows
                    readonly property bool running: windows.length > 0
                    readonly property bool focused: windows.some(w => w.activated)
                    implicitWidth: 48
                    implicitHeight: 52

                    Rectangle {
                        anchors { fill: parent; bottomMargin: 6 }
                        radius: 14
                        color: appHover.hovered ? Theme.surface : "transparent"
                        Behavior on color { ColorAnimation { duration: 100 } }
                    }

                    IconImage {
                        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 7 }
                        implicitSize: 30
                        source: Quickshell.iconPath(app.modelData.entry?.icon ?? app.modelData.id, "application-x-executable")
                    }

                    // Running / focused indicator
                    Rectangle {
                        visible: app.running
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                        width: app.focused ? 14 : 5
                        height: 4
                        radius: 2
                        color: app.focused ? Theme.accent : Theme.muted
                        Behavior on width { NumberAnimation { duration: 120 } }
                    }

                    HoverHandler { id: appHover }
                    TapHandler {
                        onTapped: {
                            if (app.running) {
                                // Cycle through this app's windows: focus the one after the active one.
                                const i = app.windows.findIndex(w => w.activated)
                                app.windows[(i + 1) % app.windows.length].activate()
                            } else if (app.modelData.entry) {
                                app.modelData.entry.execute()
                            }
                        }
                    }
                    TapHandler {
                        acceptedButtons: Qt.MiddleButton
                        onTapped: if (app.modelData.entry) app.modelData.entry.execute()
                    }

                    // Tooltip-ish label
                    Rectangle {
                        visible: appHover.hovered
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.top; bottomMargin: 4 }
                        width: label.implicitWidth + 16
                        height: 24
                        radius: 12
                        color: Theme.surface
                        Text {
                            id: label
                            anchors.centerIn: parent
                            text: app.modelData.entry?.name ?? app.modelData.id
                            color: Theme.text
                            font { family: Theme.font; pixelSize: 12 }
                        }
                    }
                }
            }
        }
    }
}
