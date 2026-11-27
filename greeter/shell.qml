//@ pragma UseQApplication
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd
import Quickshell.Services.UPower
import Quickshell.Networking
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

// ledge login greeter for greetd (design: "v5 — Login greeter"). Same material, accent and
// wallpaper as the lock screen, lightly blurred, nothing about the user shown before login.
// Runs fullscreen inside cage:
//   /etc/greetd/config.toml: command = "cage -s -m last -- qs -p /usr/share/ledge-greeter/shell.qml"
// Without greetd (run from a normal session) it is a preview that never logs in.
//
// One PAM conversation per selected user, started as soon as the user is picked, so a first
// fingerprint step works. Each greetd message sets the state: secret prompt = password,
// visible prompt = code, info = hint (fingerprint), error = red line.
ShellRoot {
    id: root

    readonly property bool preview: !Greetd.available

    // --- Users and sessions ----------------------------------------------------------------
    property var users: []          // [{ name, full }]
    property int userIndex: 0       // users.length = "Other…"
    readonly property bool other: userIndex === users.length
    property string otherName: ""   // typed on the "Other…" entry
    readonly property string userName: other ? otherName : (users[userIndex]?.name ?? "")
    readonly property string userLabel: other ? (otherName || "Other…") : (users[userIndex]?.full || userName)
    property var sessions: []       // [{ id, name, exec }]
    property int sessionIndex: 0
    readonly property var session: sessions[sessionIndex] ?? null

    property var last: ({})
    property int loaded: 0          // users + sessions + last file
    onLoadedChanged: if (loaded === 2) restoreLast()
    // The user's Settings › Lock and login choices (written by the shell; missing = remember).
    property var prefs: ({})
    FileView {
        id: prefsFile
        path: Theme.stateDir + "/settings.json"
        printErrors: false
        blockLoading: true
        watchChanges: false
    }
    function restoreLast() {
        try { prefs = JSON.parse(prefsFile.text()) } catch (e) {}
        const ui = prefs.rememberUser === false ? -1 : users.findIndex(u => u.name === last.user)
        if (ui >= 0) userIndex = ui
        const si = prefs.rememberSession === false ? -1 : sessions.findIndex(s => s.id === last.session)
        const h = sessions.findIndex(s => s.id === "hyprland")
        sessionIndex = si >= 0 ? si : Math.max(0, h)
        startAuth()
    }
    function saveLast() {
        lastFile.setText(JSON.stringify({ user: userName, session: session?.id ?? "" }) + "\n")
    }
    FileView {
        id: lastFile
        path: Theme.stateDir + "/state/last.json"
        printErrors: false
        blockLoading: true
        watchChanges: false
    }

    // Real people: uid 1000-59999 with a login shell.
    Process {
        running: true
        command: ["getent", "passwd"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = []
                for (const line of text.split("\n")) {
                    const f = line.split(":")
                    const uid = Number(f[2])
                    if (f.length < 7 || uid < 1000 || uid >= 60000) continue
                    if (/(nologin|false)$/.test(f[6])) continue
                    out.push({ name: f[0], full: (f[4] ?? "").split(",")[0] || f[0] })
                }
                root.users = out
                root.loaded++
            }
        }
    }

    // Wayland sessions from their .desktop files (hidden ones skipped).
    Process {
        running: true
        command: ["sh", "-c",
            'for f in /usr/share/wayland-sessions/*.desktop; do ' +
            '  grep -qiE "^(Hidden|NoDisplay)=true" "$f" && continue; ' +
            '  printf "%s\\t%s\\t%s\\t%s\\n" "$(basename "$f" .desktop)" ' +
            '    "$(grep -m1 "^Name=" "$f" | cut -d= -f2-)" "$(grep -m1 "^Exec=" "$f" | cut -d= -f2-)" ' +
            '    "$(grep -m1 "^DesktopNames=" "$f" | cut -d= -f2-)"; ' +
            'done']
        stdout: StdioCollector {
            onStreamFinished: {
                root.sessions = text.split("\n").filter(l => l !== "").map(l => {
                    const [id, name, exec, desktopNames] = l.split("\t")
                    // DesktopNames is ;-separated; XDG_CURRENT_DESKTOP wants :-separated.
                    const desktops = (desktopNames ?? "").split(";").filter(d => d !== "").join(":")
                    return { id, name, exec, desktops }
                }).filter(s => s.exec)
                try { root.last = JSON.parse(lastFile.text()) } catch (e) {}
                root.loaded++
            }
        }
    }

    // --- Read-only status: host, layout, Wi-Fi, battery -----------------------------------------
    FileView { id: hostFile; path: "/etc/hostname"; printErrors: false; blockLoading: true; watchChanges: false }
    readonly property string host: hostFile.text().trim()
    property string layout: ""
    Process {
        running: true
        command: ["sh", "-c", "localectl status | sed -n 's/.*X11 Layout: *//p'"]
        stdout: StdioCollector { onStreamFinished: root.layout = (text.trim().split(",")[0] || "").toUpperCase() }
    }
    readonly property var wifiNet: {
        for (const d of Networking.devices.values) {
            if (d.type !== DeviceType.Wifi) continue
            const n = d.networks.values.find(n => n.connected)
            if (n) return n
        }
        return null
    }
    readonly property var battery: UPower.displayDevice
    readonly property real batteryFrac: {
        const p = battery?.percentage ?? 0
        return p <= 1 ? p : p / 100
    }

    // Caps Lock from the keyboard LED (no compositor IPC inside cage).
    property bool caps: false
    Process {
        running: true
        command: ["sh", "-c", 'while :; do c=0; for l in /sys/class/leds/*::capslock/brightness; do ' +
            '[ "$(cat "$l" 2>/dev/null)" -gt 0 ] 2>/dev/null && c=1; done; echo $c; sleep 0.3; done']
        stdout: SplitParser { onRead: line => root.caps = line.trim() === "1" }
    }

    // --- Authentication ------------------------------------------------------------------------
    // mode: "password" | "code" (visible prompt) | "username" (Other…) | "finger" | "starting" | "locked"
    property string mode: "password"
    property bool waiting: false      // greetd asked for a response
    property string pending: ""      // typed before the prompt arrived
    property bool busy: false        // response sent, waiting for greetd
    property string error: ""
    property string info: ""
    property int lockLeft: 0         // pam_faillock countdown (s)

    function startAuth() {
        waiting = false; busy = false; pending = ""; info = ""
        if (lockLeft > 0) mode = "locked"
        else if (other && otherName === "") mode = "username"
        else mode = "password"
        if (preview) return
        // greetd answers cancel asynchronously: a createSession sent before the state is
        // Inactive again fails with "session not ready" and wedges the connection.
        if (Greetd.state !== GreetdState.Inactive) {
            wantCreate = true
            Greetd.cancelSession()
            return
        }
        createNow()
    }
    property bool wantCreate: false
    function createNow() {
        wantCreate = false
        if (userName === "" || mode === "username") return
        Greetd.createSession(userName)
    }
    function pickUser(i) {
        const n = users.length + 1
        const next = ((i % n) + n) % n
        if (next === userIndex || mode === "starting") return
        userIndex = next
        error = ""
        if (other) otherName = ""
        startAuth()
    }

    function submit(text) {
        if (busy || mode === "starting" || mode === "locked") return
        error = ""
        if (mode === "username") {
            if (text.trim() === "") return
            otherName = text.trim()
            startAuth()
            return
        }
        if (text === "") return
        if (preview) { busy = true; previewFail.restart(); return }
        if (waiting) { waiting = false; busy = true; Greetd.respond(text) }
        else { pending = text; busy = true }
    }
    Timer {
        id: previewFail
        interval: 700
        onTriggered: { root.busy = false; root.error = "Preview — greetd is not running"; win.fail() }
    }

    // "(5 minutes left to unlock)" / "(30 seconds left …)" from pam_faillock.
    function parseLock(msg) {
        const m = /(\d+)\s*minutes?\s*left/i.exec(msg)
        const s = /(\d+)\s*seconds?\s*left/i.exec(msg)
        const secs = m ? Number(m[1]) * 60 : s ? Number(s[1]) : (/account is locked/i.test(msg) ? 60 : 0)
        if (secs > 0) { lockLeft = secs; mode = "locked" }
        return secs > 0
    }
    Timer {
        interval: 1000
        repeat: true
        running: root.lockLeft > 0
        onTriggered: { if (--root.lockLeft === 0) { root.error = ""; root.startAuth() } }
    }

    Connections {
        target: Greetd
        function onStateChanged() {
            if (Greetd.state === GreetdState.Inactive && root.wantCreate) root.createNow()
        }
        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (responseRequired) {
                root.waiting = true
                root.mode = echoResponse ? "code" : "password"
                // Password prompts are self-explanatory; others ("Verification code:") are shown.
                root.info = /^password:?\s*$/i.test(message.trim()) ? "" : message.replace(/:\s*$/, "")
                if (root.pending !== "" && !echoResponse) {
                    const p = root.pending
                    root.pending = ""
                    root.waiting = false
                    Greetd.respond(p)
                } else {
                    root.pending = ""
                    root.busy = false
                }
            } else if (error) {
                if (!root.parseLock(message)) root.error = message
            } else if (/finger|swipe|touch/i.test(message)) {
                root.mode = "finger"
                root.info = "Touch the fingerprint reader"
            } else {
                root.info = message
            }
        }
        function onAuthFailure(message) {
            root.busy = false
            if (!root.parseLock(message))
                root.error = message && !/authentication failure/i.test(message) ? message : "Wrong password"
            win.fail()
            Greetd.cancelSession()
            restart.restart()
        }
        function onReadyToLaunch() {
            root.saveLast()
            root.busy = false
            root.mode = "starting"
            root.info = "Starting " + (root.session?.name ?? "session") + "…"
            launchTimer.restart()
        }
        function onError(message) {
            root.busy = false
            root.error = (root.mode === "starting" ? (root.session?.name ?? "The session") + " failed to start: " : "") + message
            root.mode = "password"
            Greetd.cancelSession()
            restart.restart()
        }
    }
    // A fresh conversation after a failure, for the same user.
    Timer { id: restart; interval: 400; onTriggered: root.startAuth() }
    // Let the progress play, then hand over (greetd wants the greeter gone right after launch).
    Timer {
        id: launchTimer
        interval: 700
        onTriggered: {
            const cmd = root.session.exec.split(/\s+/).filter(a => a !== "" && !/^%[a-zA-Z]$/.test(a))
            // The wrapper stops a stale graphical-session.target, then execs the session
            // (see dist/greeter-session.sh). greetd space-joins argv, so no inline sh -c.
            // Like GDM, export the session's DesktopNames as XDG_CURRENT_DESKTOP: gnome-session
            // doesn't set it, and GNOME Settings exits when it lacks "GNOME".
            const env = ["XDG_SESSION_TYPE=wayland", "XDG_SESSION_DESKTOP=" + root.session.id]
            if (root.session.desktops) env.push("XDG_CURRENT_DESKTOP=" + root.session.desktops)
            Greetd.launch(["/usr/share/ledge-greeter/session.sh"].concat(cmd), env)
        }
    }

    function power(action) {
        if (preview) { console.log("[preview] systemctl " + action); return }
        Quickshell.execDetached(["systemctl", action])
    }

    // --- Pieces ----------------------------------------------------------------------------------
    // Circle with the AccountsService icon, or the initial.
    component Avatar: Rectangle {
        id: av
        property string name
        property bool selected: false
        readonly property int size: selected ? 76 : 56
        width: size; height: size; radius: size / 2
        color: selected ? Theme.surface3 : Theme.surface2
        border { width: selected ? 2 : 1; color: selected ? Theme.accent : Theme.border }
        Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Text {
            anchors.centerIn: parent
            visible: img.status !== Image.Ready
            text: av.name === "" ? "?" : av.name.slice(0, 1).toUpperCase()
            color: av.selected ? Theme.accent : Theme.textSoft
            font { family: Theme.fontNum; pixelSize: av.selected ? 28 : 20; weight: Font.Medium }
        }
        Image {
            id: img
            anchors { fill: parent; margins: av.selected ? 3 : 2 }
            source: av.name !== "" ? "file:///var/lib/AccountsService/icons/" + av.name : ""
            sourceSize { width: 152; height: 152 }
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
        }
        Rectangle { id: mask; anchors.fill: img; radius: width / 2; layer.enabled: true; visible: false }
        MultiEffect {
            anchors.fill: img
            visible: img.status === Image.Ready
            source: img
            maskEnabled: true
            maskSource: mask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }
    }

    // Glass chip / round button material (top chips, power buttons).
    component Glass: Rectangle {
        radius: height / 2
        color: Qt.rgba(12 / 255, 13 / 255, 16 / 255, 0.7)
        border { width: 1; color: Qt.rgba(1, 1, 1, 0.08) }
    }

    // Like the lock screen: every button needs a second press ("Confirm") within 3 s.
    component PowerButton: Glass {
        id: pb
        property string icon
        property string label
        property bool confirm: false
        property bool armed: false
        signal activated()
        height: 44
        width: armed ? 44 + againText.implicitWidth + 8 : 44
        color: armed ? Theme.accent : Qt.rgba(12 / 255, 13 / 255, 16 / 255, 0.7)
        Behavior on width { NumberAnimation { duration: 120 } }
        Accessible.name: label
        Row {
            anchors.centerIn: parent
            spacing: 6
            Icon { name: pb.icon; color: pb.armed ? Theme.accentInk : Theme.textSoft; font.pixelSize: 18; anchors.verticalCenter: parent.verticalCenter }
            Text {
                id: againText
                visible: pb.armed
                text: "Confirm"
                color: Theme.accentInk
                anchors.verticalCenter: parent.verticalCenter
                font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
            }
        }
        Timer { id: disarm; interval: 3000; onTriggered: pb.armed = false }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        TapHandler {
            onTapped: {
                if (!pb.confirm || pb.armed) { pb.armed = false; pb.activated() }
                else { pb.armed = true; disarm.restart() }
            }
        }
    }

    // --- Window ----------------------------------------------------------------------------------
    FloatingWindow {
        id: win
        visible: true
        color: Theme.bg
        title: "ledge greeter"
        implicitWidth: 1440
        implicitHeight: 900

        property bool menuOpen: false
        readonly property bool typing: field.text !== ""
        readonly property bool fieldShown: root.mode !== "finger" && root.mode !== "starting"
        readonly property bool visibleText: root.mode === "code" || root.mode === "username"
        readonly property bool statusIsError: root.error !== "" && !root.busy
        // Status line under the field; the "Enter to sign in" hint sits beside the session chip.
        readonly property string statusText: root.mode === "locked" ? "Too many attempts — try again in " + root.lockLeft + " s"
            : root.busy ? "Checking…"
            : root.error !== "" ? root.error
            : root.mode === "username" ? "Type the account name, then press Enter"
            : root.info !== "" ? root.info
            : root.caps ? "Caps Lock is on"
            : ""

        function submit() {
            const t = field.text
            field.text = ""
            root.submit(t)
        }
        function inside(item, scenePt) {
            if (!item.visible) return false
            const l = item.mapFromItem(null, scenePt.x, scenePt.y)
            return l.x >= 0 && l.y >= 0 && l.x < item.width && l.y < item.height
        }
        function fail() { field.text = ""; shake.restart(); field.forceActiveFocus() }

        SystemClock { id: clock; precision: SystemClock.Minutes }

        Item {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: win.menuOpen = false

            // Lightly blurred, dimmed wallpaper.
            Image {
                id: wall
                anchors.fill: parent
                source: "file://" + Theme.wallpaper
                sourceSize.width: 1280
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                visible: false
            }
            MultiEffect {
                anchors.fill: parent
                source: wall
                autoPaddingEnabled: false
                blurEnabled: true
                blurMax: 32
                blur: 0.6
                saturation: 0.1
            }
            Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.4) }
            // Clicking anywhere else closes the session menu.
            // Handlers are passive, so this also sees taps on the chip and menu: skip those.
            TapHandler {
                onTapped: p => {
                    const s = p.scenePosition
                    if (!win.inside(chip, s) && !win.inside(sessionMenu, s)) win.menuOpen = false
                }
            }

            // Top: host (left); layout, Wi-Fi, battery (right). Read-only.
            Glass {
                anchors { left: parent.left; top: parent.top; leftMargin: 32; topMargin: 28 }
                height: 40
                width: hostRow.implicitWidth + 32
                visible: root.host !== ""
                Row {
                    id: hostRow
                    anchors.centerIn: parent
                    spacing: 10
                    Icon { name: "computer"; color: Theme.textSoft; font.pixelSize: 16; anchors.verticalCenter: parent.verticalCenter }
                    Text { text: root.host; color: Theme.textSoft; font { family: Theme.font; pixelSize: Theme.fsLabel } anchors.verticalCenter: parent.verticalCenter }
                }
            }
            Glass {
                anchors { right: parent.right; top: parent.top; rightMargin: 32; topMargin: 28 }
                height: 40
                width: statusRow.implicitWidth + 32
                Row {
                    id: statusRow
                    anchors.centerIn: parent
                    spacing: 14
                    Rectangle {
                        visible: root.layout !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        width: layoutText.implicitWidth + 14
                        height: 22
                        radius: 8
                        color: Theme.border
                        Text {
                            id: layoutText
                            anchors.centerIn: parent
                            text: root.layout
                            color: Theme.muted
                            font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.DemiBold }
                        }
                    }
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: root.wifiNet ? "wifi" : (Networking.wifiEnabled ? "wifi_find" : "wifi_off")
                        color: Theme.textSoft
                        font.pixelSize: 18
                        Accessible.name: root.wifiNet ? "Wi-Fi connected" : "Wi-Fi not connected"
                    }
                    Row {
                        visible: root.battery?.isPresent ?? false
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: !UPower.onBattery ? "battery_charging_full"
                                : root.batteryFrac > 0.9 ? "battery_full"
                                : "battery_" + Math.max(0, Math.min(6, Math.round(root.batteryFrac * 7) - 1)) + "_bar"
                            color: Theme.textSoft
                            font.pixelSize: 20
                            rotation: 90
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Math.round(root.batteryFrac * 100) + "%"
                            color: Theme.textSoft
                            font { family: Theme.fontNum; pixelSize: Theme.fsLabel }
                        }
                    }
                }
            }

            // Preview badge (not running under greetd)
            Rectangle {
                visible: root.preview
                anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 34 }
                height: 28
                width: previewText.implicitWidth + 24
                radius: 14
                color: Theme.attention
                Text {
                    id: previewText
                    anchors.centerIn: parent
                    text: "Preview — greetd is not running, nothing will log in"
                    color: Theme.attentionInk
                    font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                }
            }

            // Glass panel with the inner card, a little above the centre.
            Rectangle {
                id: panel
                x: (parent.width - width) / 2
                y: (parent.height - height) / 2 - height * 0.02
                width: Math.min(560, parent.width - 64)
                height: card.height + 32
                radius: 36
                color: Qt.rgba(12 / 255, 13 / 255, 16 / 255, 0.78)
                border { width: 1; color: Qt.rgba(1, 1, 1, 0.07) }
                layer.enabled: true
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: Qt.rgba(0, 0, 0, 0.45)
                    shadowBlur: 1
                    shadowVerticalOffset: 30
                }

                transform: Translate { id: shakeT }
                SequentialAnimation {
                    id: shake
                    NumberAnimation { target: shakeT; property: "x"; to: -10; duration: 50 }
                    NumberAnimation { target: shakeT; property: "x"; to: 10; duration: 70 }
                    NumberAnimation { target: shakeT; property: "x"; to: -6; duration: 60 }
                    NumberAnimation { target: shakeT; property: "x"; to: 0; duration: 50 }
                }

                Rectangle {
                    id: card
                    x: 16; y: 16
                    width: parent.width - 32
                    height: col.implicitHeight + 36 + 28
                    radius: 24
                    color: Theme.surface

                    ColumnLayout {
                        id: col
                        anchors { top: parent.top; topMargin: 36; horizontalCenter: parent.horizontalCenter }
                        width: parent.width - 64
                        spacing: 0

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: Qt.formatDateTime(clock.date, "HH:mm")
                            color: Theme.text
                            font { family: Theme.fontNum; pixelSize: 84; weight: Font.Medium; letterSpacing: -2 }
                            lineHeight: 0.95
                            lineHeightMode: Text.ProportionalHeight
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.topMargin: 12
                            text: Qt.formatDateTime(clock.date, "dddd, d MMMM")
                            color: Theme.textSoft
                            font { family: Theme.font; pixelSize: Theme.fsTitle }
                        }

                        // Users: the selected one large; "Other…" as a dashed circle. ←/→ with an empty field.
                        Row {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.topMargin: 36
                            Layout.preferredHeight: 80
                            spacing: 18
                            Repeater {
                                model: root.users
                                Avatar {
                                    required property var modelData
                                    required property int index
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: modelData.name
                                    selected: index === root.userIndex
                                    Accessible.name: modelData.full
                                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                                    TapHandler { onTapped: { root.pickUser(index); field.forceActiveFocus() } }
                                }
                            }
                            // Other user
                            Item {
                                anchors.verticalCenter: parent.verticalCenter
                                width: root.other ? 76 : 56
                                height: width
                                Accessible.name: "Other user"
                                Shape_ { anchors.fill: parent; selected: root.other }
                                Icon {
                                    anchors.centerIn: parent
                                    name: root.other && root.otherName !== "" ? "" : "add"
                                    color: root.other ? Theme.accent : Theme.textSoft
                                    font.pixelSize: 20
                                }
                                Text {
                                    anchors.centerIn: parent
                                    visible: root.other && root.otherName !== ""
                                    text: root.otherName.slice(0, 1).toUpperCase()
                                    color: Theme.accent
                                    font { family: Theme.fontNum; pixelSize: 28; weight: Font.Medium }
                                }
                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: { root.pickUser(root.users.length); field.forceActiveFocus() } }
                            }
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.topMargin: 12
                            text: root.userLabel
                            color: Theme.text
                            font { family: Theme.font; pixelSize: Theme.fsTitle; weight: Font.Medium }
                        }

                        // Field, or the fingerprint badge, or the start-up progress.
                        Item {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.topMargin: 18
                            Layout.preferredWidth: 400
                            Layout.preferredHeight: 52

                            Rectangle {
                                anchors.fill: parent
                                visible: win.fieldShown
                                radius: 26
                                color: Theme.surface2
                                border {
                                    width: 1
                                    color: win.statusIsError ? Theme.error
                                        : root.mode === "code" ? Theme.accent
                                        : root.caps && !root.busy ? Theme.attention
                                        : (win.typing && !root.busy) ? Theme.accent
                                        : Theme.border
                                }
                                opacity: root.busy || root.mode === "locked" ? 0.6 : 1

                                RowLayout {
                                    anchors { fill: parent; leftMargin: 18; rightMargin: 6 }
                                    spacing: 10

                                    Icon {
                                        name: root.mode === "code" ? "key" : root.mode === "username" ? "person" : "lock"
                                        color: Theme.muted
                                        font.pixelSize: 18
                                    }
                                    TextInput {
                                        id: field
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        echoMode: win.visibleText ? TextInput.Normal : TextInput.Password
                                        passwordCharacter: "•"
                                        color: Theme.text
                                        enabled: !root.busy && root.mode !== "locked" && root.mode !== "starting"
                                        focus: true
                                        clip: true
                                        font {
                                            family: Theme.font
                                            pixelSize: win.visibleText ? 16 : 18
                                            letterSpacing: win.visibleText ? (root.mode === "code" ? 4 : 0) : 4
                                        }
                                        onAccepted: win.submit()
                                        onTextChanged: if (text !== "") root.error = ""
                                        onEnabledChanged: if (enabled) forceActiveFocus()
                                        Component.onCompleted: forceActiveFocus()
                                        Keys.onLeftPressed: e => { if (text === "") root.pickUser(root.userIndex - 1); else e.accepted = false }
                                        Keys.onRightPressed: e => { if (text === "") root.pickUser(root.userIndex + 1); else e.accepted = false }
                                        Keys.onEscapePressed: { win.menuOpen = false; if (root.other && root.otherName !== "") { root.otherName = ""; root.startAuth() } }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: field.text === ""
                                            text: root.mode === "locked" ? "Wait " + root.lockLeft + " s"
                                                : root.mode === "username" ? "Username"
                                                : root.mode === "code" ? "Code"
                                                : "Password"
                                            color: Theme.muted
                                            font { family: Theme.font; pixelSize: 16 }
                                        }
                                    }
                                    Rectangle {
                                        id: goBtn
                                        readonly property bool lit: !root.busy && root.mode !== "locked" && (win.typing || root.mode === "password")
                                        Layout.preferredWidth: 40
                                        Layout.preferredHeight: 40
                                        radius: 20
                                        color: lit ? Theme.accent : Theme.border
                                        Icon {
                                            id: goIcon
                                            anchors.centerIn: parent
                                            name: root.busy ? "progress_activity" : root.mode === "locked" ? "schedule" : "arrow_forward"
                                            color: goBtn.lit ? Theme.accentInk : Theme.muted
                                            font.pixelSize: 18
                                            RotationAnimation on rotation {
                                                running: root.busy
                                                from: 0; to: 360; duration: 900
                                                loops: Animation.Infinite
                                                onRunningChanged: if (!running) goIcon.rotation = 0
                                            }
                                        }
                                        Accessible.name: "Sign in"
                                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                                        TapHandler { onTapped: win.submit() }
                                    }
                                }
                            }

                            // Fingerprint step
                            Rectangle {
                                visible: root.mode === "finger"
                                anchors.centerIn: parent
                                width: 64; height: 64; radius: 32
                                color: Theme.surface2
                                border { width: 2; color: Theme.accent }
                                Icon { anchors.centerIn: parent; name: "fingerprint"; color: Theme.accent; font.pixelSize: 32 }
                            }

                            // Starting the session
                            RowLayout {
                                visible: root.mode === "starting"
                                anchors { fill: parent; leftMargin: 20; rightMargin: 20 }
                                spacing: 14
                                Icon {
                                    id: spin
                                    name: "progress_activity"
                                    color: Theme.accent
                                    font.pixelSize: 22
                                    RotationAnimation on rotation { running: root.mode === "starting"; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 6
                                    radius: 3
                                    color: Theme.border
                                    Rectangle {
                                        height: parent.height
                                        radius: 3
                                        color: Theme.accent
                                        width: root.mode === "starting" ? parent.width * 0.9 : 0
                                        Behavior on width { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
                                    }
                                }
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.maximumWidth: 380
                            Layout.topMargin: 10
                            visible: win.statusText !== ""
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            text: win.statusText
                            color: win.statusIsError || root.mode === "locked" ? Theme.error
                                : root.caps && root.error === "" && root.info === "" && !root.busy ? Theme.attentionText
                                : root.mode === "starting" ? Theme.textSoft
                                : Theme.muted
                            font { family: Theme.font; pixelSize: Theme.fsBody }
                        }

                        // Session chip (menu opens upward) + hint
                        Item {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.topMargin: 14
                            Layout.preferredWidth: 400
                            Layout.preferredHeight: 36
                            z: 2

                            Rectangle {
                                id: chip
                                height: 36
                                width: chipRow.implicitWidth + 22
                                radius: 18
                                color: chipHover.hovered ? Theme.surface3 : Theme.surface2
                                border { width: 1; color: Theme.border }
                                Row {
                                    id: chipRow
                                    anchors { verticalCenter: parent.verticalCenter; left: parent.left; leftMargin: 10 }
                                    spacing: 8
                                    Icon { name: "desktop_windows"; color: Theme.textSoft; font.pixelSize: 16; anchors.verticalCenter: parent.verticalCenter }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.session?.name ?? "No sessions found"
                                        color: Theme.textSoft
                                        font { family: Theme.font; pixelSize: Theme.fsLabel }
                                    }
                                    Icon { name: win.menuOpen ? "expand_more" : "expand_less"; color: Theme.textSoft; font.pixelSize: 16; anchors.verticalCenter: parent.verticalCenter }
                                }
                                Accessible.name: "Session: " + (root.session?.name ?? "")
                                HoverHandler { id: chipHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: win.menuOpen = !win.menuOpen }
                            }
                            Text {
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                text: root.mode === "code" || root.mode === "username" ? "Enter to continue" : "Enter to sign in"
                                color: Theme.muted
                                font { family: Theme.font; pixelSize: Theme.fsBody }
                            }

                            // Session menu, above the chip
                            Rectangle {
                                id: sessionMenu
                                visible: win.menuOpen
                                anchors { left: parent.left; bottom: chip.top; bottomMargin: 8 }
                                width: 240
                                height: menuCol.implicitHeight + 12
                                radius: 18
                                color: Theme.surface2
                                border { width: 1; color: Theme.border }
                                layer.enabled: true
                                layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, 0.5); shadowBlur: 0.8; shadowVerticalOffset: 16 }
                                Column {
                                    id: menuCol
                                    anchors { fill: parent; margins: 6 }
                                    spacing: 2
                                    Text {
                                        leftPadding: 10; topPadding: 8; bottomPadding: 4
                                        text: "SESSION"
                                        color: Theme.muted
                                        font { family: Theme.font; pixelSize: Theme.fsCaption; letterSpacing: 1 }
                                    }
                                    Repeater {
                                        model: root.sessions
                                        Rectangle {
                                            required property var modelData
                                            required property int index
                                            readonly property bool on: index === root.sessionIndex
                                            width: menuCol.width
                                            height: 44
                                            radius: 12
                                            color: on || rowHover.hovered ? Theme.border : "transparent"
                                            Text {
                                                anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                                                text: modelData.name
                                                color: Theme.text
                                                font { family: Theme.font; pixelSize: 14 }
                                            }
                                            Icon {
                                                visible: parent.on
                                                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                                name: "check"
                                                color: Theme.accent
                                                font.pixelSize: 16
                                            }
                                            HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
                                            TapHandler {
                                                onTapped: { root.sessionIndex = index; win.menuOpen = false; field.forceActiveFocus() }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Suspend, restart, power off
            Row {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 28 }
                spacing: 12
                PowerButton { id: suspendBtn; icon: "bedtime"; label: "Suspend"; confirm: true; onActivated: root.power("suspend"); onArmedChanged: if (armed) { rebootBtn.armed = false; offBtn.armed = false } }
                PowerButton { id: rebootBtn; icon: "restart_alt"; label: "Restart"; confirm: true; onActivated: root.power("reboot"); onArmedChanged: if (armed) { suspendBtn.armed = false; offBtn.armed = false } }
                PowerButton { id: offBtn; icon: "power_settings_new"; label: "Power off"; confirm: true; onActivated: root.power("poweroff"); onArmedChanged: if (armed) { suspendBtn.armed = false; rebootBtn.armed = false } }
            }
        }
    }

    // Dashed circle for "Other user".
    component Shape_: Item {
        property bool selected: false
        Canvas {
            anchors.fill: parent
            property bool sel: parent.selected
            property color stroke: sel ? Theme.accent : "#5b616c"
            onSelChanged: requestPaint()
            onWidthChanged: requestPaint()
            onStrokeChanged: requestPaint()
            onPaint: {
                const c = getContext("2d")
                c.reset()
                c.strokeStyle = stroke
                c.lineWidth = sel ? 2 : 1
                c.setLineDash(sel ? [] : [3, 3])
                c.beginPath()
                c.arc(width / 2, height / 2, width / 2 - c.lineWidth, 0, Math.PI * 2)
                c.stroke()
            }
        }
    }
}
