import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Pam
import Quickshell.Services.UPower
import QtQuick
import QtQuick.Layouts

// Session lock (ext-session-lock). The compositor keeps the session locked even if this shell
// crashes, and every screen, including ones plugged in while locked, gets its own lock surface.
Scope {
    id: root

    readonly property bool locked: lock.locked
    readonly property string user: Quickshell.env("USER") ?? ""

    // Attempt limiting: three wrong passwords lock input for 30 s.
    readonly property int maxAttempts: 3
    readonly property int waitSeconds: 30
    property int fails: 0
    property int waitLeft: 0

    // Active keyboard layout as a short badge ("US"), refreshed on layout switches.
    property string layoutBadge: ""

    // Crash recovery: while locked, a marker file exists in the runtime dir (tmpfs, per Wayland
    // display). The compositor keeps the session locked if this shell dies; a restarted shell finds
    // the marker and takes the lock again, so it can show the password prompt instead of leaving a
    // locked screen nobody can answer.
    readonly property string marker: (Quickshell.env("XDG_RUNTIME_DIR") ?? "/tmp") + "/ledge-locked-" + (Quickshell.env("WAYLAND_DISPLAY") ?? "0")

    function lock_() {
        if (!lock.locked) Quickshell.execDetached(["touch", marker])
        lock.locked = true
        layoutReader.running = true
    }

    // Every unlock goes through here so the marker never outlives the lock.
    function unlock_() {
        lock.locked = false
        Quickshell.execDetached(["rm", "-f", marker])
    }

    Process {
        command: ["test", "-f", root.marker]
        running: true
        onExited: code => { if (code === 0) root.lock_() }
    }

    // Dev mode only: unlock without a password so the nested session can be recovered.
    function devUnlock() { if (Session.dev) unlock_() }

    Connections {
        target: Session
        function onLockRequested() { root.lock_() }
    }

    // `loginctl lock-session` (hypridle, lid, etc.) emits a Lock signal on the system bus.
    // Disabled in dev: the nested session would otherwise react to the host's lock requests.
    Process {
        running: !Session.dev
        command: ["dbus-monitor", "--system", "type='signal',interface='org.freedesktop.login1.Session',member='Lock'"]
        stdout: SplitParser {
            onRead: line => { if (line.indexOf("member=Lock") >= 0) root.lock_() }
        }
    }

    Process {
        id: layoutReader
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const kb = JSON.parse(text).keyboards.find(k => k.main) ?? JSON.parse(text).keyboards[0]
                    const name = kb?.active_keymap ?? ""
                    const m = name.match(/\(([^)]+)\)/)      // "English (US)" -> "US"
                    root.layoutBadge = (m ? m[1] : name.slice(0, 2)).toUpperCase()
                } catch (e) {
                    root.layoutBadge = ""
                }
            }
        }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) { if (root.locked && event.name === "activelayout") layoutReader.running = true }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.waitLeft > 0
        onTriggered: {
            root.waitLeft -= 1
            if (root.waitLeft === 0) { root.fails = 0; pam.error = "" }
        }
    }

    PamContext {
        id: pam
        config: "login"
        user: root.user

        property string password: ""
        property string error: ""
        property bool busy: false

        function submit(pw) {
            if (busy || pw === "" || root.waitLeft > 0) return
            password = pw
            error = ""
            busy = true
            start()
        }

        // PAM asks for the password; answer once with the stored one, then forget it.
        onResponseRequiredChanged: {
            if (!responseRequired) return
            respond(password)
            password = ""
        }
        onCompleted: result => {
            busy = false
            password = ""
            if (result === PamResult.Success) {
                root.fails = 0
                root.unlock_()
                return
            }
            root.fails += 1
            if (root.fails >= root.maxAttempts) {
                root.waitLeft = root.waitSeconds
                error = ""
            } else {
                const left = root.maxAttempts - root.fails
                error = "Wrong password — " + left + (left === 1 ? " attempt" : " attempts") + " before " + root.waitSeconds + " s wait"
            }
        }
    }

    WlSessionLock {
        id: lock


        surface: Component {
            WlSessionLockSurface {
                id: surface
                color: Theme.bg

                SystemClock { id: clock; precision: SystemClock.Minutes }

                readonly property string statusText: root.waitLeft > 0
                    ? "Too many attempts — try again in " + root.waitLeft + " s"
                    : (pam.busy ? "Checking…" : pam.error)
                readonly property bool statusIsError: root.waitLeft > 0 || (pam.error !== "" && !pam.busy)

                // Whatever happens, keep the field focused so typing always lands in it.
                Component.onCompleted: field.forceActiveFocus()
                TapHandler { onTapped: field.forceActiveFocus() }

                // Clock + date
                ColumnLayout {
                    anchors { top: parent.top; topMargin: parent.height / 6; horizontalCenter: parent.horizontalCenter }
                    spacing: 6
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Qt.formatDateTime(clock.date, "HH:mm")
                        color: Theme.text
                        font { family: Theme.fontNum; pixelSize: Theme.fsClock; weight: Font.Medium; letterSpacing: -4 }
                        lineHeight: 1
                        lineHeightMode: Text.ProportionalHeight
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Qt.formatDateTime(clock.date, "dddd, d MMMM")
                        color: Theme.textSoft
                        font { family: Theme.font; pixelSize: Theme.fsTitle; weight: Font.Medium }
                    }
                }

                // Unlock form
                ColumnLayout {
                    anchors { top: parent.top; topMargin: parent.height / 6 + 132 + 6 + 24 + 120; horizontalCenter: parent.horizontalCenter }
                    spacing: 14

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 72
                        Layout.preferredHeight: 72
                        radius: 36
                        color: Theme.surface3
                        Text {
                            anchors.centerIn: parent
                            text: root.user.slice(0, 1).toUpperCase()
                            color: Theme.text
                            font { family: Theme.fontNum; pixelSize: Theme.fsHeading; weight: Font.DemiBold }
                        }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.user
                        color: Theme.text
                        font { family: Theme.font; pixelSize: Theme.fsLead; weight: Font.DemiBold }
                    }

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 320
                        Layout.preferredHeight: 48
                        radius: 24
                        color: Theme.surface
                        border.width: 2
                        border.color: surface.statusIsError ? Theme.attention : Theme.accent
                        opacity: pam.busy || root.waitLeft > 0 ? 0.6 : 1

                        RowLayout {
                            anchors { fill: parent; leftMargin: 18; rightMargin: 5 }
                            spacing: 10

                            TextInput {
                                id: field
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                echoMode: TextInput.Password
                                passwordCharacter: "•"
                                color: Theme.text
                                enabled: !pam.busy && root.waitLeft === 0
                                clip: true
                                font { family: Theme.font; pixelSize: Theme.fsTitle; weight: Font.Medium; letterSpacing: 3 }
                                onAccepted: { pam.submit(text); text = "" }
                                onTextChanged: if (text !== "" && root.waitLeft === 0) pam.error = ""

                                Text {
                                    visible: field.text === ""
                                    text: "Password"
                                    color: Theme.muted
                                    font { family: Theme.font; pixelSize: Theme.fsTitle; weight: Font.Medium }
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 36
                                Layout.preferredHeight: 36
                                radius: 18
                                color: Theme.accent
                                Icon {
                                    anchors.centerIn: parent
                                    name: "arrow_forward"
                                    color: Theme.accentInk
                                    font.pixelSize: Theme.fsIcon
                                }
                                TapHandler { onTapped: { pam.submit(field.text); field.text = "" } }
                            }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredHeight: 18
                        text: surface.statusText
                        color: surface.statusIsError ? Theme.error : Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsLabel }
                    }
                }

                // Bottom left: battery, layout, hidden notifications
                RowLayout {
                    anchors { left: parent.left; leftMargin: 32; bottom: parent.bottom; bottomMargin: 28 }
                    spacing: 14

                    RowLayout {
                        visible: UPower.displayDevice?.isPresent ?? false
                        spacing: 6
                        Icon { name: UPower.onBattery ? "battery_5_bar" : "battery_charging_full"; color: Theme.textSoft }
                        Text {
                            readonly property real p: UPower.displayDevice?.percentage ?? 0
                            text: Math.round(p <= 1 ? p * 100 : p) + "%"
                            color: Theme.textSoft
                            font { family: Theme.font; pixelSize: Theme.fsLabel }
                        }
                    }
                    Rectangle {
                        visible: root.layoutBadge !== ""
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: badge.implicitWidth + 16
                        radius: 6
                        color: Theme.surface
                        Text {
                            id: badge
                            anchors.centerIn: parent
                            text: root.layoutBadge
                            color: Theme.textSoft
                            font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                        }
                    }
                    Text {
                        visible: Notifs.count > 0
                        text: Notifs.count + (Notifs.count === 1 ? " notification" : " notifications") + " hidden"
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsLabel }
                    }
                }

                // Bottom right: suspend, restart, shut down (second click confirms)
                RowLayout {
                    anchors { right: parent.right; rightMargin: 28; bottom: parent.bottom; bottomMargin: 20 }
                    spacing: 8
                    SessionButton { size: 44; icon: "bedtime"; label: "Suspend"; confirm: true; onActivated: Session.suspend() }
                    SessionButton { size: 44; icon: "restart_alt"; label: "Restart"; confirm: true; onActivated: Session.reboot() }
                    SessionButton { size: 44; icon: "power_settings_new"; label: "Shut down"; confirm: true; onActivated: Session.shutdown() }
                }
            }
        }
    }
}
