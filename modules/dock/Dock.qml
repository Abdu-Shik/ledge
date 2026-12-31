import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// Bottom edge drawer: pinned apps + other running apps. Hover the bottom edge (or
// `qs ipc call popups toggle dock`) to raise it. Click focuses a window (cycling if the app has
// several) or launches the app; middle click launches a new instance; right click opens a menu
// (new window, the app's actions, pin / unpin / move, close).
PanelWindow {
    id: win

    // Settings › Launcher and edges › Dock size: tile, icon and slot sizes scale together.
    readonly property real unit: ({ small: 0.82, medium: 1, large: 1.18 })[Prefs.launcher.dockSize] ?? 1
    readonly property real dockHeight: Math.round(72 * unit)
    // At most 90% of the screen wide; past that the row scrolls sideways with the wheel.
    readonly property real maxWidth: (screen?.width ?? 1920) * 0.9
    readonly property real stripHeight: 4
    property bool hovered: false
    // Pinned (keybind / IPC) opens only on the screen under the cursor.
    readonly property bool pinned: Popups.pinned === "dock" && Popups.pinnedScreen === (screen?.name ?? "")
    // Also stays up while its right-click menu is open (the pointer leaves the pill for it).
    readonly property bool shown: hovered || pinned || appMenu.visible

    function close() {
        Popups.close()
        hovered = false
    }

    // Pinned: a click outside, or Esc, closes it.
    HyprlandFocusGrab {
        windows: [win, appMenu]
        active: win.pinned
        onCleared: win.close()
    }
    // Set when the dock hides. If the pointer is on the strip at that moment (it left the pill along
    // the bottom edge), the strip must be left before it can reopen the dock, instead of bouncing.
    property bool suppressed: false
    onShownChanged: if (!shown) { suppressed = true; unsuppress.restart() }
    Timer { id: unsuppress; interval: 300; onTriggered: if (!stripHover.hovered) win.suppressed = false }

    // One item per app: pinned first, then other running apps. Windows are grouped by desktop entry.
    readonly property var items: {
        const byKey = {}
        for (const t of ToplevelManager.toplevels.values) {
            const e = DesktopEntries.heuristicLookup(t.appId)
            const k = e ? e.id : (t.appId || "").toLowerCase()
            if (!byKey[k]) byKey[k] = { entry: e, id: k, windows: [] }
            byKey[k].windows.push(t)
        }
        const out = []
        for (const e of Apps.dock) {
            out.push({ entry: e, id: e.id, windows: byKey[e.id]?.windows ?? [], pinned: true })
            delete byKey[e.id]
        }
        for (const k of Object.keys(byKey)) out.push(byKey[k])
        return out
    }
    readonly property var pinnedItems: items.filter(i => i.pinned === true)
    readonly property var runningItems: items.filter(i => i.pinned !== true)

    function showMenu(item, x, y, app) {
        const e = app.entry, wins = app.windows
        const items = []
        if (e) {
            const actions = e.actions ?? []
            // Skip our "New window" when the app has its own action for it.
            const ownNew = actions.some(a => a.name.toLowerCase() === "new window")
            if (!wins.length) items.push({ text: "Open", icon: "open_in_new", action: () => Launches.launch(e) })
            else if (!ownNew) items.push({ text: "New window", icon: "add", action: () => Launches.launch(e) })
            for (const a of actions)
                items.push({ text: a.name, icon: "subdirectory_arrow_right", action: () => Launches.launch(e, a) })
            items.push({ separator: true })
            if (Apps.isPinned(e.id)) {
                const i = Apps.pinned.findIndex(p => p.id === e.id)
                items.push({ text: "Move left", icon: "chevron_left", enabled: i > 0, action: () => Apps.move(e.id, -1) })
                items.push({ text: "Move right", icon: "chevron_right", enabled: i < Apps.dock.length - 1, action: () => Apps.move(e.id, 1) })
                items.push({ text: "Unpin", icon: "keep_off", action: () => Apps.unpin(e.id) })
            } else {
                items.push({ text: "Pin", icon: "keep", action: () => Apps.pin(e.id) })
            }
        }
        if (wins.length) {
            if (items.length) items.push({ separator: true })
            items.push({
                text: wins.length > 1 ? "Close " + wins.length + " windows" : "Close window",
                icon: "close", danger: true,
                action: () => { for (const w of wins) w.close() }
            })
        }
        // Menu coordinates are screen coordinates: the dock window sits on the bottom edge.
        const p = item.mapToItem(null, x, y)
        if (items.length) appMenu.open(win.screen, p.x, p.y + (win.screen?.height ?? 0) - win.height, items)
    }

    ContextMenu {
        id: appMenu
        // Opens upward from the click; back on the pill after it closes, stay up unless the
        // pointer is elsewhere.
        upward: true
        onDismissed: { closeTimer.stop(); win.hovered = true; grace.restart() }
    }

    anchors { bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    implicitHeight: dockHeight
    mask: Region { item: shown ? pill : (Theme.edgeOn("bottom") ? strip : null) }
    WlrLayershell.namespace: "ledge-dock"
    WlrLayershell.keyboardFocus: pinned ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Item {
        id: strip
        // Same width as the dock, centred under it, on any screen size. At least 240 px so a dock
        // with one or two apps still has an edge that is easy to hit.
        height: win.stripHeight
        width: Math.max(pill.width, 240)
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
        // Open only after the pointer has rested on the edge, so a passing cursor does not trigger it.
        HoverHandler {
            id: stripHover
            enabled: Theme.edgeOn("bottom")
            onHoveredChanged: {
                if (hovered) { if (!win.suppressed) dwell.restart() }
                else { dwell.stop(); win.suppressed = false }
            }
        }
        Timer { id: dwell; interval: Theme.edgeDwell; onTriggered: { closeTimer.stop(); win.hovered = true; grace.restart() } }
        // The strip is wider than the pill and stops receiving events once the mask switches to the
        // pill, so the pill's HoverHandler may never see an enter (and thus never an exit). Close
        // again unless the pointer reaches the pill shortly after it slides up.
        Timer { id: grace; interval: 400; onTriggered: if (!pillHover.hovered) win.hovered = false }
    }

    // Rounded bottom screen corners. Outside the mask, so they never catch the pointer.
    Ear { corner: "bottomLeft"; size: Theme.radius; anchors { left: parent.left; bottom: parent.bottom } }
    Ear { corner: "bottomRight"; size: Theme.radius; anchors { right: parent.right; bottom: parent.bottom } }

    Rectangle {
        id: pill
        // Fits its apps; grows and shrinks smoothly as apps open, close or get pinned.
        width: scroller.width + 28
        Behavior on width { NumberAnimation { duration: Theme.ms(180); easing.type: Easing.OutCubic } }
        height: win.dockHeight
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
        anchors.bottomMargin: win.shown ? 0 : -height
        visible: anchors.bottomMargin > -height + 1
        color: Theme.bg
        topLeftRadius: Theme.drawerRadius
        topRightRadius: Theme.drawerRadius
        Behavior on anchors.bottomMargin { NumberAnimation { duration: Theme.ms(220); easing.type: Easing.OutCubic } }

        focus: true
        Keys.onEscapePressed: win.close()

        // Concave fillets where the dock meets the bottom edge.
        Ear { corner: "bottomRight"; anchors { right: parent.left; bottom: parent.bottom } }
        Ear { corner: "bottomLeft"; anchors { left: parent.right; bottom: parent.bottom } }

        HoverHandler {
            id: pillHover
            onHoveredChanged: {
                if (hovered) { grace.stop(); closeTimer.stop(); win.hovered = true }
                else closeTimer.restart()
            }
        }
        Timer { id: closeTimer; interval: 0; onTriggered: win.hovered = false }

        Flickable {
            id: scroller
            anchors.centerIn: parent
            width: Math.min(row.implicitWidth, win.maxWidth - 28)
            height: row.implicitHeight
            contentWidth: row.implicitWidth
            contentHeight: row.implicitHeight
            interactive: false
            clip: true

            RowLayout {
                id: row
                spacing: 8

                Repeater { model: win.pinnedItems; delegate: appDelegate }

                // Divider between pinned apps and other running apps; only when both exist.
                Rectangle {
                    visible: win.pinnedItems.length > 0 && win.runningItems.length > 0
                    Layout.alignment: Qt.AlignVCenter
                    Layout.leftMargin: 2
                    Layout.rightMargin: 2
                    implicitWidth: 1
                    implicitHeight: Math.round(36 * win.unit)
                    color: Theme.border
                }

                Repeater { model: win.runningItems; delegate: appDelegate }
            }
        }

        // Wheel scrolls the row sideways, only when it is wider than the dock can show. No buttons
        // or hover, so clicks and hover still reach the icons.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            cursorShape: undefined   // MouseArea sets an arrow cursor by default; unset it so the items below keep theirs
            onWheel: wheel => {
                const over = scroller.contentWidth - scroller.width
                if (over <= 0) { wheel.accepted = false; return }
                const d = wheel.pixelDelta.y || wheel.pixelDelta.x
                    ? (wheel.pixelDelta.y || wheel.pixelDelta.x) * 2
                    : (wheel.angleDelta.y || wheel.angleDelta.x) / 120 * 120
                scroller.contentX = Math.max(0, Math.min(scroller.contentX - d, over))
            }
        }
    }

    // One dock icon: pinned apps and other running apps use the same delegate.
    Component {
        id: appDelegate

        Item {
            id: app
            required property var modelData
            readonly property var windows: modelData.windows
            readonly property bool running: windows.length > 0

            implicitWidth: Math.round(52 * win.unit)
            implicitHeight: Math.round(62 * win.unit)

            ColumnLayout {
                anchors.fill: parent
                spacing: 5

                Item { Layout.fillHeight: true }
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Math.round(44 * win.unit)
                    Layout.preferredHeight: Math.round(44 * win.unit)
                    radius: Math.round(12 * win.unit)
                    color: appHover.hovered ? Theme.surface3 : Theme.surface2
                    Behavior on color { ColorAnimation { duration: Theme.ms(100) } }

                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: Math.round(28 * win.unit)
                        source: Quickshell.iconPath(app.modelData.entry?.icon ?? app.modelData.id, "application-x-executable")
                    }
                }
                // Running indicator; always takes its space so icons do not jump.
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 5
                    Layout.preferredHeight: 5
                    radius: 3
                    color: app.running && Prefs.launcher.runningDots ? Theme.accent : "transparent"
                }
                Item { Layout.fillHeight: true }
            }

            HoverHandler { id: appHover; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                onTapped: {
                    if (app.running) {
                        const i = app.windows.findIndex(w => w.activated)
                        app.windows[(i + 1) % app.windows.length].activate()
                    } else if (app.modelData.entry) {
                        Launches.launch(app.modelData.entry)
                    }
                }
            }
            TapHandler {
                acceptedButtons: Qt.MiddleButton
                onTapped: if (app.modelData.entry) Launches.launch(app.modelData.entry)
            }
            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: (p) => win.showMenu(app, p.position.x, p.position.y, app.modelData)
            }
        }
    }
}
