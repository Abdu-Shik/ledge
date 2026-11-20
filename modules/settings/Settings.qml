import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// Settings window: a full-screen overlay on the focused screen with a centred panel, sections in
// a sidebar on the left. Click outside or Esc closes it. Open with
// `qs ipc call popups settings <page>` (or `toggle settings` for the last page shown).
PanelWindow {
    id: win

    readonly property bool wanted: Popups.pinned === "settings"
    readonly property bool focusedHere: (Hyprland.focusedMonitor?.name ?? "") === (screen?.name ?? "")
    readonly property bool shown: wanted && focusedHere

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    // Stays mapped until the scrim and panel have faded out.
    visible: shown || scrim.opacity > 0 || panel.opacity > 0
    mask: Region { item: shown ? scrim : null }
    WlrLayershell.namespace: "ledge-settings"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onShownChanged: if (shown && Popups.settingsPage === "displays") Displays.load()

    readonly property var sections: [
        { id: "appearance", label: "Appearance", icon: "palette", page: appearancePage },
        { id: "island", label: "Island", icon: "web_asset", page: islandPage },
        { id: "bar", label: "Bar", icon: "toolbar", page: barPage },
        { id: "launcher", label: "Launcher and edges", icon: "apps", page: launcherPage },
        { id: "notifications", label: "Notifications", icon: "notifications", page: notificationsPage },
        { id: "capture", label: "Capture", icon: "screenshot_region", page: capturePage },
        { id: "displays", label: "Displays", icon: "desktop_windows", page: displaysPage },
        { id: "lock", label: "Lock and login", icon: "lock", page: lockPage },
        { id: "power", label: "Power and session", icon: "power_settings_new", page: powerPage },
        { id: "shortcuts", label: "Shortcuts", icon: "keyboard", page: shortcutsPage },
        { id: "about", label: "About", icon: "info", page: aboutPage }
    ]
    readonly property int current: Math.max(0, sections.findIndex(s => s.id === Popups.settingsPage))
    function step(d) {
        Popups.settingsPage = sections[(current + d + sections.length) % sections.length].id
    }

    // Motion: the scrim only fades (never moves); the panel fades in with a small rise and scale,
    // starting just after the scrim. Closing is quicker than opening. Hyprland's own layer
    // animation is off for this namespace (dist/keybinds.lua), or it would slide everything.

    // Click-outside catcher + dim
    Rectangle {
        id: scrim
        anchors.fill: parent
        color: Qt.rgba(0.02, 0.02, 0.03, 0.55)
        opacity: win.shown ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Theme.ms(win.shown ? 180 : 120); easing.type: Easing.OutCubic }
        }
        TapHandler { onTapped: Popups.close() }
    }

    Rectangle {
        id: panel
        anchors.centerIn: parent
        width: Math.min(1000, parent.width - 80)
        height: Math.min(640, parent.height - 100)
        radius: 22
        // Darker than the tiles so raised and flat rows both stand off it.
        color: Qt.darker(Theme.surface, 1.4)
        border.width: 1
        border.color: Theme.border
        opacity: win.shown ? 1 : 0
        scale: win.shown ? 1 : 0.97
        transformOrigin: Item.Center
        transform: Translate {
            y: win.shown ? 0 : 12
            Behavior on y {
                SequentialAnimation {
                    PauseAnimation { duration: Theme.ms(win.shown ? 40 : 0) }
                    NumberAnimation { duration: Theme.ms(win.shown ? 220 : 120); easing.type: Easing.OutCubic }
                }
            }
        }
        Behavior on opacity {
            SequentialAnimation {
                PauseAnimation { duration: Theme.ms(win.shown ? 40 : 0) }
                NumberAnimation { duration: Theme.ms(win.shown ? 200 : 120); easing.type: Easing.OutCubic }
            }
        }
        Behavior on scale {
            SequentialAnimation {
                PauseAnimation { duration: Theme.ms(win.shown ? 40 : 0) }
                NumberAnimation { duration: Theme.ms(win.shown ? 220 : 120); easing.type: Easing.OutCubic }
            }
        }
        clip: true
        focus: true
        Keys.onEscapePressed: Popups.close()
        // Up / Down, Ctrl+Tab / Ctrl+Shift+Tab and Ctrl+PgDown / Ctrl+PgUp move between sections.
        Keys.onPressed: e => {
            const ctrl = e.modifiers & Qt.ControlModifier
            if (e.key === Qt.Key_Down || (ctrl && (e.key === Qt.Key_Tab || e.key === Qt.Key_PageDown))) win.step(1)
            else if (e.key === Qt.Key_Up || (ctrl && (e.key === Qt.Key_Backtab || e.key === Qt.Key_PageUp))) win.step(-1)
            else return
            e.accepted = true
        }
        // Swallow taps so they do not reach the scrim.
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // Sidebar
            Rectangle {
                Layout.preferredWidth: 220
                Layout.fillHeight: true
                color: Qt.darker(Theme.surface, 2.1)
                topLeftRadius: panel.radius
                bottomLeftRadius: panel.radius

                ColumnLayout {
                    anchors { fill: parent; margins: 12; topMargin: 22; bottomMargin: 16 }
                    spacing: 4

                    Text {
                        Layout.leftMargin: 12
                        Layout.bottomMargin: 14
                        text: "Settings"
                        color: Theme.text
                        font { family: Theme.fontNum; pixelSize: 18; weight: Font.DemiBold }
                    }

                    Repeater {
                        model: win.sections
                        Rectangle {
                            id: navItem
                            required property var modelData
                            required property int index
                            readonly property bool on: index === win.current
                            Layout.fillWidth: true
                            Layout.preferredHeight: 40
                            radius: 12
                            color: on ? Theme.surface2 : navHover.hovered ? Theme.surface : "transparent"

                            RowLayout {
                                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                                spacing: 10
                                Icon {
                                    name: navItem.modelData.icon
                                    color: navItem.on ? Theme.text : Theme.muted
                                    font.pixelSize: Theme.fsTitle
                                }
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: navItem.modelData.label
                                    color: navItem.on ? Theme.text : Theme.muted
                                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.Medium }
                                }
                            }
                            HoverHandler { id: navHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                onTapped: {
                                    Popups.settingsPage = navItem.modelData.id
                                    panel.forceActiveFocus()
                                }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        Layout.rightMargin: 12
                        wrapMode: Text.Wrap
                        text: Popups.settingsPage === "displays" ? "Display changes wait for Apply." : "Changes apply immediately."
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsCaption }
                    }
                }
            }

            // Page
            Loader {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 26
                Layout.leftMargin: 30
                Layout.rightMargin: 30
                sourceComponent: win.sections[win.current].page
            }
        }

        // "Keep these settings?" with automatic revert
        Rectangle {
            anchors.fill: parent
            visible: Displays.confirming
            color: Qt.rgba(0.02, 0.02, 0.03, 0.6)
            TapHandler {}

            Rectangle {
                anchors.centerIn: parent
                width: 420
                height: dialogCol.implicitHeight + 48
                radius: 18
                color: Theme.surface2
                border.width: 1
                border.color: Theme.border

                ColumnLayout {
                    id: dialogCol
                    anchors { fill: parent; margins: 24 }
                    spacing: 14
                    Text {
                        text: "Keep these display settings?"
                        color: Theme.text
                        font { family: Theme.fontNum; pixelSize: Theme.fsTitle; weight: Font.DemiBold }
                    }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        textFormat: Text.RichText
                        text: "Reverting to the previous settings in <b><font color='" + Theme.accent + "'>" + Displays.countdown
                              + " s</font></b>. If the screen went black, wait — nothing to press."
                        color: Theme.textSoft
                        font { family: Theme.font; pixelSize: Theme.fsLabel }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 4
                        radius: 2
                        color: Theme.track
                        Rectangle {
                            width: parent.width * Displays.countdown / Displays.revertSeconds
                            height: parent.height
                            radius: 2
                            color: Theme.accent
                            Behavior on width { NumberAnimation { duration: Theme.ms(900) } }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Item { Layout.fillWidth: true }
                        Rectangle {
                            Layout.preferredHeight: 40
                            Layout.preferredWidth: 80
                            radius: 10
                            color: "transparent"
                            border.width: 1
                            border.color: Theme.border
                            Text { anchors.centerIn: parent; text: "Revert"; color: Theme.text; font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.Medium } }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: Displays.revert() }
                        }
                        Rectangle {
                            Layout.preferredHeight: 40
                            Layout.preferredWidth: 120
                            radius: 10
                            color: Theme.accent
                            Text { anchors.centerIn: parent; text: "Keep changes"; color: Theme.accentInk; font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold } }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: Displays.keep() }
                        }
                    }
                }
            }
        }
    }

    Component { id: displaysPage; DisplaysPage {} }
    Component { id: appearancePage; AppearancePage {} }
    Component { id: barPage; PendingPage { title: "Bar"; description: "The left and right pills. The centre pill is the island." } }
    Component { id: launcherPage; PendingPage { title: "Launcher and edges"; description: "The three screen edges, the launcher search and the dock." } }
    Component { id: lockPage; PendingPage { title: "Lock and login"; description: "The lockscreen and the login screen." } }
    Component { id: aboutPage; PendingPage { title: "About"; description: "What is running and where its files live." } }
    Component { id: islandPage; PendingPage { title: "Island"; description: "How the central notch opens, what it shows and what the closed notch may display." } }
    Component { id: notificationsPage; NotificationsPage {} }
    Component { id: capturePage; PendingPage { title: "Capture"; description: "Screenshots and screen recording." } }
    Component { id: powerPage; PendingPage { title: "Power and session"; description: "Confirmations, countdown and locking. Suspend never asks." } }
    Component { id: shortcutsPage; PendingPage { title: "Shortcuts"; description: "Actions you can bind to keys. Hyprland owns the binding; these run shell actions over IPC." } }
}
