import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// Power page of the status popup (Popups.detail === "power").
//   menu:    Suspend / Log out / Restart / Shut down. Suspend runs at once; the rest ask first
//            unless turned off in Settings › Power and session.
//   confirm: countdown card (length from Settings); Enter acts now, Esc or Cancel goes back.
//   blocked: logind block inhibitors exist, so no countdown; list them and offer "anyway".
FocusScope {
    id: page
    Layout.fillWidth: true
    implicitHeight: col.implicitHeight

    readonly property bool active: Popups.detail === "power"
    property string stage: "menu"          // "menu" / "confirm" / "blocked"
    property string action: ""             // "logout" / "reboot" / "shutdown"
    property int index: 0
    property int remaining: 10
    property var blockers: []              // [{ who, why }]

    readonly property var actions: [
        { id: "suspend",  icon: "bedtime",            title: "Suspend",   sub: "Sleep, apps keep running",     hint: "Now" },
        { id: "logout",   icon: "logout",             title: "Log out",   sub: "End this session",             hint: "Asks first" },
        { id: "reboot",   icon: "restart_alt",        title: "Restart",   sub: "Close everything, boot again", hint: "Asks first" },
        { id: "shutdown", icon: "power_settings_new", title: "Shut down", sub: "Close everything, power off",  hint: "Asks first" }
    ]
    // Settings › Power and session › Ask before
    function asks(id) {
        return id === "logout" ? Prefs.power.confirmLogout
            : id === "reboot" ? Prefs.power.confirmRestart
            : id === "shutdown" ? Prefs.power.confirmShutdown : false
    }
    readonly property var current: actions.find(a => a.id === action) ?? actions[3]
    readonly property string verb: ({ logout: "Logging out", reboot: "Restarting", shutdown: "Shutting down" })[action] ?? ""

    // The page pins the popup open (hover would drop it mid-choice); leaving it drops our pin.
    property bool pinnedHere: false
    onActiveChanged: {
        stage = "menu"
        index = 0
        countdown.stop()
        if (active) {
            if (Popups.pinned !== "status") { Popups.pinned = "status"; pinnedHere = true }
            forceActiveFocus()
        } else if (pinnedHere) {
            pinnedHere = false
            if (Popups.pinned === "status") Popups.pinned = ""
        }
    }

    function choose(i) {
        const a = actions[i]
        if (a.id === "suspend") { Popups.close(); Session.suspend(); return }
        action = a.id
        index = i
        if (a.id === "logout") { if (asks("logout")) startCountdown(); else run(false); return }
        // Restart / shut down: ask logind for block inhibitors first, even when not asking:
        // blocking apps are always listed before anything closes.
        blockers = []
        inhibitors.running = true
    }

    function startCountdown() {
        remaining = Prefs.power.countdown
        stage = "confirm"
        countdown.restart()
        forceActiveFocus()
    }

    function cancel() {
        countdown.stop()
        stage = "menu"
        forceActiveFocus()
    }

    function run(force) {
        countdown.stop()
        const a = action
        Popups.close()
        if (a === "logout") Session.logout()
        else if (a === "reboot") Session.reboot(force)
        else if (a === "shutdown") Session.shutdown(force)
    }

    Timer {
        id: countdown
        interval: 1000
        repeat: true
        onTriggered: if (--page.remaining <= 0) page.run(false)
    }

    // ListInhibitors: a(ssssuu) = what, who, why, mode, uid, pid.
    Process {
        id: inhibitors
        command: ["busctl", "--system", "--json=short", "call", "org.freedesktop.login1",
                  "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "ListInhibitors"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = []
                try {
                    list = JSON.parse(text).data[0]
                        .filter(i => i[3] === "block" && i[0].split(":").includes("shutdown"))
                        .map(i => ({ who: i[1], why: i[2] }))
                } catch (e) {}
                page.blockers = list
                if (!page.active) return
                if (list.length > 0) { page.stage = "blocked"; page.forceActiveFocus() }
                else if (page.asks(page.action)) page.startCountdown()
                else page.run(false)
            }
        }
    }

    Keys.onPressed: e => {
        if (e.key === Qt.Key_Escape) {
            if (stage === "menu") Popups.detail = ""
            else cancel()
        } else if (stage === "menu" && e.key === Qt.Key_Down) {
            index = (index + 1) % actions.length
        } else if (stage === "menu" && e.key === Qt.Key_Up) {
            index = (index + actions.length - 1) % actions.length
        } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
            if (stage === "menu") choose(index)
            else if (stage === "confirm") run(false)
            else return                      // blocked: Enter does not force it
        } else return
        e.accepted = true
    }

    component Pill: Rectangle {
        id: pill
        property string label
        property bool warn: false
        signal tapped()
        Layout.preferredHeight: 34
        Layout.preferredWidth: pillText.implicitWidth + 28
        radius: 17
        color: warn ? (pillHover.hovered ? "#3a2c1e" : Theme.attentionSurface)
                    : (pillHover.hovered ? Theme.dim : Theme.surface3)
        Text {
            id: pillText
            anchors.centerIn: parent
            text: pill.label
            color: pill.warn ? Theme.attentionText : Theme.text
            font { family: Theme.font; pixelSize: Theme.fsBody; weight: pill.warn ? Font.DemiBold : Font.Medium }
        }
        HoverHandler { id: pillHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: pill.tapped() }
    }

    ColumnLayout {
        id: col
        width: parent.width
        spacing: 6

        // Header: back + page title
        Rectangle {
            Layout.preferredHeight: 36
            Layout.preferredWidth: backRow.implicitWidth + 20
            radius: 18
            color: backHover.hovered ? Theme.surface2 : Theme.surface
            RowLayout {
                id: backRow
                anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 8 }
                spacing: 4
                Icon { name: "chevron_left"; font.pixelSize: Theme.fsIcon }
                Text {
                    text: page.stage === "menu" ? "Power" : page.current.title
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.fsLead; weight: Font.DemiBold }
                }
            }
            HoverHandler { id: backHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: page.stage === "menu" ? Popups.detail = "" : page.cancel() }
        }

        // Menu
        Repeater {
            model: page.stage === "menu" ? page.actions : []
            Rectangle {
                id: row
                required property var modelData
                required property int index
                readonly property bool selected: page.index === index
                Layout.fillWidth: true
                Layout.preferredHeight: 48
                radius: 14
                color: rowHover.hovered || selected ? Theme.surface2 : Theme.surface
                border.width: selected ? 2 : 0
                border.color: Theme.text

                RowLayout {
                    anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                    spacing: 12
                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 10
                        color: Theme.surface3
                        Icon { anchors.centerIn: parent; name: row.modelData.icon; font.pixelSize: 18 }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            text: row.modelData.title
                            color: Theme.text
                            font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                        }
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: row.modelData.sub
                            color: Theme.muted
                            font { family: Theme.font; pixelSize: Theme.fsBody }
                        }
                    }
                    Text {
                        text: row.modelData.id === "suspend" || page.asks(row.modelData.id) ? row.modelData.hint : "Now"
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsCaption }
                    }
                }
                HoverHandler {
                    id: rowHover
                    cursorShape: Qt.PointingHandCursor
                    onHoveredChanged: if (hovered) page.index = row.index
                }
                TapHandler { onTapped: page.choose(row.index) }
            }
        }

        // Confirm (countdown) / blocked card
        Rectangle {
            visible: page.stage !== "menu"
            Layout.fillWidth: true
            Layout.preferredHeight: card.implicitHeight + 34
            radius: 14
            color: Theme.surface

            ColumnLayout {
                id: card
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Rectangle {
                        Layout.preferredWidth: 40
                        Layout.preferredHeight: 40
                        radius: 12
                        color: Theme.attentionSurface
                        Icon { anchors.centerIn: parent; name: page.current.icon; color: Theme.attention; font.pixelSize: 18 }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            Layout.fillWidth: true
                            text: page.stage === "blocked"
                                ? (page.blockers.length === 1 ? "1 app is still busy" : page.blockers.length + " apps are still busy")
                                : page.verb + " in " + page.remaining + " s"
                            color: page.stage === "blocked" ? Theme.attentionText : Theme.text
                            font { family: Theme.fontNum; pixelSize: 15; weight: Font.DemiBold }
                        }
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: page.stage === "blocked" ? "No countdown, so nothing is closed by surprise."
                                : page.action === "logout" ? "Open apps will be closed."
                                : "Open apps will be closed. Nothing is blocking it."
                            color: Theme.textSoft
                            font { family: Theme.font; pixelSize: Theme.fsBody }
                        }
                    }
                }

                // Blockers, as logind reports them
                Repeater {
                    model: page.stage === "blocked" ? page.blockers : []
                    Rectangle {
                        id: blocker
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 44
                        radius: 10
                        color: Theme.surface2
                        RowLayout {
                            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                            spacing: 10
                            Rectangle {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                radius: 8
                                color: Theme.surface3
                                Text {
                                    anchors.centerIn: parent
                                    text: blocker.modelData.who.slice(0, 2)
                                    color: Theme.accent
                                    font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: blocker.modelData.who
                                    color: Theme.text
                                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: blocker.modelData.why
                                    color: Theme.muted
                                    font { family: Theme.font; pixelSize: Theme.fsBody }
                                }
                            }
                        }
                    }
                }

                RowLayout {
                    spacing: 8
                    Pill { label: "Cancel"; onTapped: page.cancel() }
                    Pill {
                        warn: true
                        label: page.current.title + (page.stage === "blocked" ? " anyway" : " now")
                        onTapped: page.run(page.stage === "blocked")
                    }
                }
            }

            // Time left (the number above is the accessible part; this is only a cue)
            Rectangle {
                visible: page.stage === "confirm"
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14; bottomMargin: 8 }
                height: 3
                radius: 2
                color: Theme.surface2
                Rectangle {
                    height: parent.height
                    radius: 2
                    color: Theme.accent
                    opacity: 0.8
                    width: parent.width * page.remaining / Prefs.power.countdown
                    Behavior on width { NumberAnimation { duration: Theme.ms(1000) } }
                }
            }
        }

        Text {
            Layout.topMargin: 6
            leftPadding: 2
            text: page.stage === "menu" ? "Up and Down to move · Enter to choose · Esc to go back"
                : page.stage === "confirm" ? "Esc cancels · Enter " + ({ logout: "logs out", reboot: "restarts", shutdown: "shuts down" })[page.action] + " at once"
                : "Esc cancels · the apps are listed by logind"
            color: Theme.muted
            font { family: Theme.font; pixelSize: Theme.fsCaption }
        }
    }
}
