import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import QtQuick
import QtQuick.Layouts

// Session lock (ext-session-lock). The compositor keeps the session locked even if this shell
// crashes, and every screen, including ones plugged in while locked, gets its own lock surface.
Scope {
    id: root

    readonly property bool locked: lock.locked

    function lock_() { lock.locked = true }

    // Dev mode only: unlock without a password so the nested session can be recovered.
    function devUnlock() { if (Session.dev) lock.locked = false }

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

    PamContext {
        id: pam
        config: "login"
        user: Quickshell.env("USER")

        property string password: ""
        property string error: ""
        property bool busy: false

        function submit(pw) {
            if (busy || pw === "") return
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
                lock.locked = false
            } else {
                error = result === PamResult.MaxTries ? "Too many attempts" : "Wrong password"
            }
        }
    }

    WlSessionLock {
        id: lock

        surface: Component {
            WlSessionLockSurface {
                id: surface
                color: Theme.bg

                SystemClock { id: clock; precision: SystemClock.Seconds }

                // Whatever happens, keep the field focused so typing always lands in it.
                Component.onCompleted: field.forceActiveFocus()

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Qt.formatDateTime(clock.date, "HH:mm")
                        color: Theme.text
                        font { family: Theme.fontNum; pixelSize: 96; weight: Font.DemiBold }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Qt.formatDateTime(clock.date, "dddd, d MMMM")
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: 18 }
                    }

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 40
                        implicitWidth: 300
                        implicitHeight: 48
                        radius: 24
                        color: Theme.surface
                        border.width: pam.error !== "" ? 2 : 0
                        border.color: Theme.attention
                        opacity: pam.busy ? 0.6 : 1

                        TextInput {
                            id: field
                            anchors { fill: parent; leftMargin: 20; rightMargin: 20 }
                            verticalAlignment: TextInput.AlignVCenter
                            horizontalAlignment: TextInput.AlignHCenter
                            echoMode: TextInput.Password
                            passwordCharacter: "•"
                            color: Theme.text
                            enabled: !pam.busy
                            font { family: Theme.font; pixelSize: 18 }
                            onAccepted: { pam.submit(text); text = "" }
                            onTextChanged: if (text !== "") pam.error = ""

                            Text {
                                anchors.centerIn: parent
                                visible: field.text === "" && !pam.busy
                                text: "Password"
                                color: Theme.muted
                                font: field.font
                            }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredHeight: 20
                        text: pam.busy ? "Checking…" : pam.error
                        color: pam.error !== "" ? Theme.attention : Theme.muted
                        font { family: Theme.font; pixelSize: 13 }
                    }
                }
            }
        }
    }
}
