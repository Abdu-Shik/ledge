import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Pam
import Quickshell.Services.UPower
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import qs.components
import qs.config
import qs.services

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

    // Lock/unlock animation length. Unlocking plays it backwards before releasing the lock.
    readonly property int animMs: 1000
    property bool unlocking: false

    function lock_() {
        // Locking again mid-unlock cancels the release; the surfaces animate back in.
        unlockTimer.stop()
        unlocking = false
        if (!lock.locked) Quickshell.execDetached(["touch", marker])
        lock.locked = true
        layoutReader.running = true
    }

    // Every unlock goes through here so the marker never outlives the lock. The surfaces play the
    // lock animation backwards first; one root timer (not one per screen) then releases the lock.
    function unlock_() {
        if (unlocking || !lock.locked) return
        unlocking = true
        unlockTimer.restart()
    }

    Timer {
        id: unlockTimer
        interval: root.animMs
        onTriggered: {
            lock.locked = false
            root.unlocking = false
            Quickshell.execDetached(["rm", "-f", root.marker])
        }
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
                    const kbs = JSON.parse(text).keyboards
                    const kb = kbs.find(k => k.main) ?? kbs[0]
                    const name = kb?.active_keymap ?? ""
                    // Keyboards can drift apart (a replugged one starts at layout 0), and the badge
                    // only shows the main one: pull every keyboard onto its layout so what the
                    // badge says is what any keyboard types. The switch re-runs this reader once.
                    if (kb && kbs.some(k => k.active_layout_index !== kb.active_layout_index))
                        Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", String(kb.active_layout_index)])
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

    // Weather for the lock screen card, from wttr.in (location guessed from the IP address).
    // Fetched on lock and every 30 min while locked. The last answer is cached on disk and shown at
    // once, so the card doesn't pop in late; with no cache yet a skeleton stands in during the fetch,
    // and the card hides only when there is neither an answer nor a fetch running.
    property var weather: null
    readonly property string weatherCache: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/ledge/weather.json"
    FileView {
        id: weatherFile
        path: root.weatherCache
        printErrors: false
        blockLoading: true
        watchChanges: false
    }
    Component.onCompleted: {
        try { root.weather = JSON.parse(weatherFile.text()) } catch (e) {}
    }
    Process {
        id: weatherFetch
        command: ["curl", "-sf", "--max-time", "8", "https://wttr.in/?format=j1"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text)
                    const c = j.current_condition[0]
                    const d = j.weather[0]
                    root.weather = {
                        temp: c.temp_C,
                        desc: c.weatherDesc[0].value.trim(),
                        code: Number(c.weatherCode),
                        wind: c.windspeedKmph,
                        high: d.maxtempC,
                        low: d.mintempC,
                        place: j.nearest_area?.[0]?.areaName?.[0]?.value ?? ""
                    }
                    Quickshell.execDetached(["mkdir", "-p", root.weatherCache.replace(/\/[^/]*$/, "")])
                    weatherFile.setText(JSON.stringify(root.weather) + "\n")
                } catch (e) {}
            }
        }
    }
    Timer {
        interval: 30 * 60 * 1000
        repeat: true
        running: root.locked && Prefs.lock.weather
        triggeredOnStart: true
        onTriggered: weatherFetch.running = true
    }
    // wttr.in weather codes to Material Symbols.
    function weatherIcon(code) {
        if (code === 113) return "sunny"
        if (code === 116) return "partly_cloudy_day"
        if (code === 119 || code === 122) return "cloud"
        if ([143, 248, 260].includes(code)) return "foggy"
        if ([200, 386, 389, 392, 395].includes(code)) return "thunderstorm"
        if ([179, 227, 230, 323, 326, 329, 332, 335, 338, 368, 371].includes(code)) return "ac_unit"
        return "rainy"
    }

    // CPU / memory / disk readings for the system card, polled only while locked.
    Binding { target: SystemStats; property: "active"; value: true; when: root.locked }

    function gb(bytes) { return (bytes / 1073741824).toFixed(bytes >= 107374182400 ? 0 : 1) }

    WlSessionLock {
        id: lock

        surface: Component {
            WlSessionLockSurface {
                id: surface
                color: Theme.bg

                SystemClock { id: clock; precision: SystemClock.Minutes }
                // Its tick timer is monotonic and stalls across suspend: re-read the time on wake.
                Connections { target: Idle; function onResumed() { clock.enabled = false; clock.enabled = true } }

                readonly property bool waiting: root.waitLeft > 0
                // Show the password in plain text (eye button). Every submit hides it again.
                property bool reveal: false
                function submit() { reveal = false; pam.submit(field.text); field.text = "" }
                readonly property bool typing: field.text !== ""
                readonly property bool statusIsError: waiting || (pam.error !== "" && !pam.busy)
                readonly property bool capsWarn: Keyboard.caps && !waiting && !pam.busy
                readonly property string statusText: waiting
                    ? "Too many attempts — try again in " + root.waitLeft + " s"
                    : pam.busy ? "Checking…"
                    : pam.error !== "" ? pam.error
                    : capsWarn ? "Caps Lock is on"
                    : typing ? "Press Enter to unlock"
                    : "Enter your password to unlock"

                // 0 = desktop, 1 = fully locked. One linear value drives every stage; each stage maps its
                // slice of the range through its own easing, so unlocking replays them in reverse:
                //   0.00-0.40  desktop blurs and dims
                //   0.10-0.50  a lock badge pops in, spinning 180 to 360 degrees
                //   0.50-1.00  the badge grows into the panel and the lock glyph fades out
                //   0.75-1.00  panel contents fade in
                property real progress: 0
                function seg(a, b) { return Math.max(0, Math.min(1, (progress - a) / (b - a))) }
                function outCubic(t) { return 1 - Math.pow(1 - t, 3) }
                function outBack(t) { const c = 1.7; return 1 + (c + 1) * Math.pow(t - 1, 3) + c * Math.pow(t - 1, 2) }
                readonly property real bgT: outCubic(seg(0, 0.4))
                readonly property real badgeT: outBack(seg(0.1, 0.5))
                readonly property real panelT: outCubic(seg(0.5, 1))
                readonly property real contentT: seg(0.75, 1)
                Behavior on progress { NumberAnimation { duration: root.animMs } }
                // The surface is not an Item, so no states: follow the root flag directly.
                Connections {
                    target: root
                    function onUnlockingChanged() { surface.progress = root.unlocking ? 0 : 1 }
                }

                // Whatever happens, keep the field focused so typing always lands in it.
                Component.onCompleted: { field.forceActiveFocus(); progress = 1 }
                // A click anywhere except on the session buttons also cancels a pending confirmation.
                TapHandler {
                    onTapped: eventPoint => {
                        field.forceActiveFocus()
                        const p = sessionRow.mapFromItem(null, eventPoint.scenePosition)
                        if (!sessionRow.contains(p)) sessionRow.disarm(null)
                    }
                }

                // Frozen copy of the desktop that blurs out as the lock comes in.
                ScreencopyView {
                    anchors.fill: parent
                    captureSource: surface.screen
                    live: false
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        autoPaddingEnabled: false
                        blurEnabled: true
                        blurMax: 64
                        blur: surface.bgT
                    }
                }

                // Blurred, dimmed wallpaper. Decoding it small keeps the blur cheap and strong.
                Image {
                    id: wall
                    anchors.fill: parent
                    source: "file://" + Theme.wallpaper
                    sourceSize.width: 640
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: false
                }
                MultiEffect {
                    anchors.fill: parent
                    source: wall
                    autoPaddingEnabled: false
                    blurEnabled: true
                    blur: 1
                    // Settings › Lock and login › Wallpaper blur
                    blurMax: ({ light: 32, medium: 64, strong: 96 })[Prefs.lock.blur] ?? 64
                    saturation: 0.15
                    opacity: surface.bgT
                }
                Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.45); opacity: surface.bgT }

                Rectangle {
                    id: panel
                    anchors.centerIn: parent
                    // Pops in as a 96 px lock badge, then grows to full size.
                    readonly property real badgeSize: 96
                    readonly property real fullW: Math.min(1160, parent.width - 64)
                    readonly property real fullH: Math.min(640, parent.height - 160)
                    width: badgeSize + (fullW - badgeSize) * surface.panelT
                    height: badgeSize + (fullH - badgeSize) * surface.panelT
                    scale: surface.badgeT
                    visible: scale > 0
                    clip: true
                    radius: 36
                    color: Qt.rgba(12 / 255, 13 / 255, 16 / 255, 0.78)
                    border { width: 1; color: Qt.rgba(1, 1, 1, 0.07) }
                    // Side columns need 300 px each plus a centre of at least 440 px; narrower screens get the centre only.
                    readonly property bool sides: fullW >= 300 * 2 + 440 + 16 * 4

                    // Lock glyph shown while the panel is still a badge; spins in with it.
                    Icon {
                        anchors.centerIn: parent
                        name: "lock"
                        filled: true
                        color: Theme.accent
                        font.pixelSize: 44
                        rotation: 180 + 180 * surface.outCubic(surface.seg(0.1, 0.5))
                        opacity: 1 - surface.seg(0.5, 0.65)
                        visible: opacity > 0
                    }

                    RowLayout {
                        // Fixed at full size so the layout doesn't reflow every frame while the panel grows.
                        anchors.centerIn: parent
                        width: panel.fullW - 32
                        height: panel.fullH - 32
                        opacity: surface.contentT
                        visible: opacity > 0
                        spacing: 16

                        // Left: weather, system
                        ColumnLayout {
                            visible: panel.sides
                            Layout.fillWidth: false
                            Layout.minimumWidth: 300
                            Layout.maximumWidth: 300
                            Layout.preferredWidth: 300
                            Layout.fillHeight: true
                            spacing: 16

                            LockCard {
                                id: weatherCard
                                readonly property bool ready: root.weather !== null
                                visible: Prefs.lock.weather && (ready || weatherFetch.running)
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { color: Theme.muted; font { family: Theme.font; pixelSize: Theme.fsLabel } text: "Weather"; Layout.fillWidth: true }
                                    Text { color: Theme.muted; font { family: Theme.font; pixelSize: Theme.fsLabel } text: root.weather?.place ?? "" }
                                }
                                // Skeleton with the same layout as the real rows, pulsing while the first fetch runs.
                                ColumnLayout {
                                    visible: !weatherCard.ready
                                    Layout.fillWidth: true
                                    spacing: 14
                                    SequentialAnimation on opacity {
                                        running: !weatherCard.ready && root.locked && !Theme.reduceMotion
                                        loops: Animation.Infinite
                                        NumberAnimation { from: 1; to: 0.4; duration: Theme.ms(700); easing.type: Easing.InOutSine }
                                        NumberAnimation { from: 0.4; to: 1; duration: Theme.ms(700); easing.type: Easing.InOutSine }
                                    }
                                    RowLayout {
                                        spacing: 16
                                        Rectangle { implicitWidth: 52; implicitHeight: 52; radius: 26; color: Theme.surface2 }
                                        ColumnLayout {
                                            spacing: 8
                                            Rectangle { implicitWidth: 72; implicitHeight: 28; radius: 8; color: Theme.surface2 }
                                            Rectangle { implicitWidth: 120; implicitHeight: 12; radius: 6; color: Theme.surface2 }
                                        }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        Repeater {
                                            model: 3
                                            Rectangle { Layout.fillWidth: true; Layout.preferredWidth: 1; implicitHeight: 56; radius: 14; color: Theme.surface2 }
                                        }
                                    }
                                }
                                RowLayout {
                                    visible: weatherCard.ready
                                    spacing: 16
                                    Icon {
                                        name: root.weatherIcon(root.weather?.code ?? 0)
                                        color: Theme.accent
                                        font.pixelSize: 52
                                    }
                                    ColumnLayout {
                                        spacing: 4
                                        Text {
                                            text: (root.weather?.temp ?? "") + "°"
                                            color: Theme.text
                                            font { family: Theme.fontNum; pixelSize: Theme.fsDisplay; weight: Font.Medium }
                                        }
                                        Text {
                                            text: root.weather?.desc ?? ""
                                            color: Theme.textSoft
                                            font { family: Theme.font; pixelSize: Theme.fsLabel }
                                        }
                                    }
                                }
                                RowLayout {
                                    visible: weatherCard.ready
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Repeater {
                                        model: [
                                            { label: "High", value: (root.weather?.high ?? "") + "°" },
                                            { label: "Low", value: (root.weather?.low ?? "") + "°" },
                                            { label: "Wind", value: (root.weather?.wind ?? "") + " km/h" }
                                        ]
                                        Rectangle {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            implicitHeight: 56
                                            radius: 14
                                            color: Theme.surface2
                                            ColumnLayout {
                                                anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                                                spacing: 2
                                                Text { text: modelData.label; color: Theme.muted; font { family: Theme.font; pixelSize: Theme.fsCaption } }
                                                Text { text: modelData.value; color: Theme.text; font { family: Theme.fontNum; pixelSize: Theme.fsTitle } }
                                            }
                                        }
                                    }
                                }
                            }

                            LockCard {
                                Layout.fillHeight: true
                                spacing: 10
                                Text { color: Theme.muted; font { family: Theme.font; pixelSize: Theme.fsLabel } text: "System" }
                                Repeater {
                                    model: [
                                        { label: "CPU", value: Math.round(SystemStats.cpu * 100) + "%", frac: SystemStats.cpu },
                                        { label: "Memory", value: root.gb(SystemStats.memUsed) + " / " + root.gb(SystemStats.memTotal) + " GB", frac: SystemStats.mem },
                                        { label: "Disk", value: root.gb(SystemStats.diskUsed) + " / " + root.gb(SystemStats.diskTotal) + " GB", frac: SystemStats.disk }
                                    ]
                                    ColumnLayout {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        spacing: 8
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text { Layout.fillWidth: true; text: modelData.label; color: Theme.textSoft; font { family: Theme.font; pixelSize: Theme.fsLabel } }
                                            Text { text: modelData.value; color: Theme.text; font { family: Theme.fontNum; pixelSize: Theme.fsLead } }
                                        }
                                        Rectangle {
                                            Layout.fillWidth: true
                                            implicitHeight: 8
                                            radius: 4
                                            color: Theme.track
                                            Rectangle {
                                                width: parent.width * Math.max(0, Math.min(1, modelData.frac))
                                                height: parent.height
                                                radius: 4
                                                color: Theme.accent
                                            }
                                        }
                                    }
                                }
                            }

                            // Battery: status chip, level, time estimate and a gauge with a 20 % marker.
                            LockCard {
                                id: batteryCard
                                readonly property var dev: UPower.displayDevice
                                readonly property real p: dev?.percentage ?? 0
                                readonly property int level: Math.round(p <= 1 ? p * 100 : p)
                                readonly property bool plugged: !UPower.onBattery
                                readonly property bool charging: plugged && dev?.state === UPowerDeviceState.Charging
                                readonly property bool full: plugged && (dev?.state === UPowerDeviceState.FullyCharged || level >= 100)
                                readonly property bool crit: !plugged && level <= 10
                                readonly property bool low: !plugged && level <= 20
                                readonly property bool hot: plugged || low
                                readonly property color tone: crit ? Theme.rec : low ? Theme.attention : Theme.accent
                                readonly property string status: full ? "Full" : charging ? "Charging" : plugged ? "Plugged in"
                                    : crit ? "Critical" : low ? "Low" : "On battery"
                                readonly property real secs: charging ? (dev?.timeToFull ?? 0) : !plugged ? (dev?.timeToEmpty ?? 0) : 0
                                function hm(s) {
                                    const m = Math.round(s / 60);
                                    return m >= 60 ? Math.floor(m / 60) + " h " + (m % 60) + " m" : m + " min";
                                }
                                readonly property string timeText: full ? "Fully charged"
                                    : secs <= 0 ? "" : hm(secs) + (charging ? " to full" : " left")

                                visible: dev?.isPresent ?? false
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { Layout.fillWidth: true; text: "Battery"; color: Theme.muted; font { family: Theme.font; pixelSize: Theme.fsLabel } }
                                    Rectangle {
                                        implicitWidth: chip.implicitWidth + 16
                                        implicitHeight: chip.implicitHeight + 6
                                        radius: 8
                                        color: batteryCard.hot ? batteryCard.tone : Theme.border
                                        Text {
                                            id: chip
                                            anchors.centerIn: parent
                                            text: batteryCard.status
                                            color: !batteryCard.hot ? Theme.textSoft : batteryCard.low ? Theme.attentionInk : Theme.accentInk
                                            font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.DemiBold }
                                        }
                                    }
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Text {
                                        text: batteryCard.level + "%"
                                        color: Theme.text
                                        font { family: Theme.fontNum; pixelSize: 40; weight: Font.Medium; letterSpacing: -1 }
                                    }
                                    Icon {
                                        visible: batteryCard.charging
                                        name: "bolt"
                                        filled: true
                                        color: batteryCard.tone
                                        font.pixelSize: 20
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: batteryCard.timeText
                                        color: Theme.textSoft
                                        font { family: Theme.font; pixelSize: Theme.fsLabel }
                                    }
                                }
                                // Gauge: outlined body, coloured fill, faint marker at the 20 % low threshold, terminal nub.
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Rectangle {
                                        id: gauge
                                        Layout.fillWidth: true
                                        implicitHeight: 28
                                        radius: 11
                                        color: "transparent"
                                        border { width: 2; color: Theme.dim }
                                        Rectangle {
                                            readonly property real inner: gauge.width - 10
                                            x: 5; y: 5
                                            height: gauge.height - 10
                                            width: Math.max(10, inner * Math.max(0, Math.min(1, batteryCard.level / 100)))
                                            radius: 8
                                            color: batteryCard.tone
                                        }
                                        Rectangle {
                                            x: gauge.width * 0.2
                                            y: 5
                                            width: 2
                                            height: gauge.height - 10
                                            radius: 1
                                            color: Qt.rgba(1, 1, 1, 0.35)
                                        }
                                    }
                                    Rectangle {
                                        implicitWidth: 5
                                        implicitHeight: 16
                                        topRightRadius: 3
                                        bottomRightRadius: 3
                                        color: Theme.dim
                                    }
                                }
                            }
                        }

                        // Centre: clock, user, password
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 400
                            clip: true
                            Layout.fillHeight: true
                            radius: 24
                            color: Theme.surface

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 0

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: Qt.formatDateTime(clock.date, "HH:mm")
                                    color: Theme.text
                                    font { family: Theme.fontNum; pixelSize: Theme.fsClock; weight: Font.Medium; letterSpacing: -4 }
                                    lineHeight: 0.95
                                    lineHeightMode: Text.ProportionalHeight
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.topMargin: 14
                                    text: Qt.formatDateTime(clock.date, "dddd, d MMMM")
                                    color: Theme.textSoft
                                    font { family: Theme.font; pixelSize: 18 }
                                }

                                Rectangle {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.topMargin: 48
                                    Layout.preferredWidth: 76
                                    Layout.preferredHeight: 76
                                    radius: 38
                                    color: Theme.surface3
                                    border { width: 2; color: Theme.accent }
                                    // Initial as the fallback when ~/.face is missing or unreadable.
                                    Text {
                                        anchors.centerIn: parent
                                        visible: avatar.status !== Image.Ready
                                        text: root.user.slice(0, 1).toUpperCase()
                                        color: Theme.accent
                                        font { family: Theme.fontNum; pixelSize: 28; weight: Font.Medium }
                                    }
                                    // ~/.face, cropped to a circle inside the accent ring.
                                    Image {
                                        id: avatar
                                        anchors { fill: parent; margins: 3 }
                                        source: "file://" + Quickshell.env("HOME") + "/.face"
                                        sourceSize { width: 152; height: 152 }
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        cache: false
                                        visible: false
                                    }
                                    Rectangle {
                                        id: avatarMask
                                        anchors.fill: avatar
                                        radius: width / 2
                                        layer.enabled: true
                                        visible: false
                                    }
                                    MultiEffect {
                                        anchors.fill: avatar
                                        visible: avatar.status === Image.Ready
                                        source: avatar
                                        maskEnabled: true
                                        maskSource: avatarMask
                                        maskThresholdMin: 0.5
                                        maskSpreadAtMin: 1
                                    }
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.topMargin: 12
                                    text: root.user
                                    color: Theme.text
                                    font { family: Theme.font; pixelSize: Theme.fsTitle; weight: Font.Medium }
                                }

                                Rectangle {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.topMargin: 20
                                    Layout.preferredWidth: 360
                                    Layout.preferredHeight: 52
                                    radius: 26
                                    color: Theme.surface2
                                    border {
                                        width: 1
                                        color: surface.statusIsError ? Theme.error
                                            : surface.capsWarn ? Theme.attention
                                            : (surface.typing && !pam.busy) ? Theme.accent
                                            : Theme.border
                                    }
                                    opacity: pam.busy || surface.waiting ? 0.6 : 1

                                    RowLayout {
                                        anchors { fill: parent; leftMargin: 18; rightMargin: 6 }
                                        spacing: 10

                                        Icon { name: "lock"; color: Theme.muted; font.pixelSize: 18 }

                                        TextInput {
                                            id: field
                                            Layout.fillWidth: true
                                            Layout.alignment: Qt.AlignVCenter
                                            echoMode: surface.reveal ? TextInput.Normal : TextInput.Password
                                            passwordCharacter: "•"
                                            color: Theme.text
                                            enabled: !pam.busy && !surface.waiting && !root.unlocking
                                            clip: true
                                            font { family: Theme.font; pixelSize: 18; letterSpacing: surface.reveal ? 0.5 : 4 }
                                            onAccepted: surface.submit()
                                            onTextChanged: if (text !== "" && !surface.waiting) pam.error = ""

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: field.text === ""
                                                text: surface.waiting ? "Wait " + root.waitLeft + " s" : "Password"
                                                color: Theme.muted
                                                font { family: Theme.font; pixelSize: 15 }
                                            }
                                        }

                                        // Eye: shows or hides the typed password.
                                        Rectangle {
                                            visible: surface.typing
                                            Layout.preferredWidth: 30
                                            Layout.preferredHeight: 30
                                            radius: 15
                                            color: eyeHover.hovered ? Theme.border : "transparent"
                                            Icon {
                                                anchors.centerIn: parent
                                                name: surface.reveal ? "visibility_off" : "visibility"
                                                color: surface.reveal ? Theme.accent : Theme.muted
                                                font.pixelSize: 18
                                            }
                                            HoverHandler { id: eyeHover; cursorShape: Qt.PointingHandCursor }
                                            TapHandler { onTapped: { surface.reveal = !surface.reveal; field.forceActiveFocus() } }
                                        }

                                        Rectangle {
                                            visible: Keyboard.caps
                                            Layout.preferredHeight: 22
                                            Layout.preferredWidth: capsText.implicitWidth + 14
                                            radius: 8
                                            color: Theme.attention
                                            Text {
                                                id: capsText
                                                anchors.centerIn: parent
                                                text: "CAPS"
                                                color: Theme.attentionInk
                                                font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.DemiBold }
                                            }
                                        }
                                        Rectangle {
                                            visible: root.layoutBadge !== ""
                                            Layout.preferredHeight: 22
                                            Layout.preferredWidth: badge.implicitWidth + 14
                                            radius: 8
                                            color: Theme.border
                                            Text {
                                                id: badge
                                                anchors.centerIn: parent
                                                text: root.layoutBadge
                                                color: Theme.muted
                                                font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.DemiBold }
                                            }
                                        }

                                        Rectangle {
                                            readonly property bool ready: surface.typing && !pam.busy && !surface.waiting
                                            Layout.preferredWidth: 40
                                            Layout.preferredHeight: 40
                                            radius: 20
                                            color: ready ? Theme.accent : Theme.border
                                            Icon {
                                                id: goIcon
                                                anchors.centerIn: parent
                                                name: pam.busy ? "progress_activity" : surface.waiting ? "schedule" : "arrow_forward"
                                                color: parent.ready ? Theme.accentInk : pam.busy ? Theme.accent : Theme.muted
                                                font.pixelSize: Theme.fsIcon
                                                RotationAnimation on rotation {
                                                    running: pam.busy
                                                    from: 0; to: 360; duration: 900
                                                    loops: Animation.Infinite
                                                    onRunningChanged: if (!running) goIcon.rotation = 0
                                                }
                                            }
                                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                                            TapHandler { onTapped: surface.submit() }
                                        }
                                    }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.topMargin: 10
                                    text: surface.statusText
                                    color: surface.statusIsError ? Theme.error
                                        : surface.capsWarn ? Theme.attentionText
                                        : Theme.muted
                                    font { family: Theme.font; pixelSize: Theme.fsBody }
                                }
                            }
                        }

                        // Right: media, notifications
                        ColumnLayout {
                            visible: panel.sides
                            Layout.fillWidth: false
                            Layout.minimumWidth: 300
                            Layout.maximumWidth: 300
                            Layout.preferredWidth: 300
                            Layout.fillHeight: true
                            spacing: 16

                            LockCard {
                                id: media
                                visible: Prefs.lock.media
                                readonly property var player: NotchState.media
                                readonly property real length: player?.lengthSupported ? player.length : 0
                                readonly property real progress: length > 0 ? Math.min(1, (player?.position ?? 0) / length) : 0
                                function time(s) {
                                    s = Math.max(0, Math.floor(s))
                                    return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
                                }

                                // MPRIS does not push the position; poll it while something plays.
                                Timer {
                                    interval: 1000
                                    repeat: true
                                    running: root.locked && (media.player?.isPlaying ?? false)
                                    onTriggered: media.player.positionChanged()
                                }

                                Text { color: Theme.muted; font { family: Theme.font; pixelSize: Theme.fsLabel } text: "Now playing" }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 14
                                    Rectangle {
                                        Layout.preferredWidth: 72
                                        Layout.preferredHeight: 72
                                        radius: 16
                                        color: Theme.surface3
                                        clip: true
                                        Icon {
                                            anchors.centerIn: parent
                                            visible: art.status !== Image.Ready
                                            name: "music_note"
                                            color: Theme.accent
                                            font.pixelSize: 28
                                        }
                                        Image {
                                            id: art
                                            anchors.fill: parent
                                            source: media.player?.trackArtUrl ?? ""
                                            fillMode: Image.PreserveAspectCrop
                                        }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 3
                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: media.player ? (media.player.trackTitle || "Unknown track") : "Nothing playing"
                                            color: Theme.text
                                            font { family: Theme.font; pixelSize: 15; weight: Font.DemiBold }
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            visible: text !== ""
                                            text: [media.player?.trackArtist ?? "", media.player?.identity ?? ""].filter(s => s !== "").join(" · ")
                                            color: Theme.muted
                                            font { family: Theme.font; pixelSize: Theme.fsLabel }
                                        }
                                    }
                                }
                                ColumnLayout {
                                    visible: media.length > 0
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: 4
                                        radius: 2
                                        color: Theme.track
                                        Rectangle { width: parent.width * media.progress; height: parent.height; radius: 2; color: Theme.accent }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { Layout.fillWidth: true; text: media.time(media.player?.position ?? 0); color: Theme.muted; font { family: Theme.fontNum; pixelSize: Theme.fsCaption } }
                                        Text { text: media.time(media.length); color: Theme.muted; font { family: Theme.fontNum; pixelSize: Theme.fsCaption } }
                                    }
                                }
                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 14
                                    opacity: media.player ? 1 : 0.35

                                    Rectangle {
                                        Layout.preferredWidth: 44
                                        Layout.preferredHeight: 44
                                        radius: 22
                                        color: Theme.surface2
                                        Icon { anchors.centerIn: parent; name: "skip_previous"; filled: true }
                                        HoverHandler { cursorShape: (media.player?.canGoPrevious ?? false) ? Qt.PointingHandCursor : Qt.ArrowCursor }
                                        TapHandler { enabled: media.player?.canGoPrevious ?? false; onTapped: media.player.previous() }
                                    }
                                    Rectangle {
                                        Layout.preferredWidth: 52
                                        Layout.preferredHeight: 52
                                        radius: 18
                                        color: Theme.accent
                                        Icon {
                                            anchors.centerIn: parent
                                            name: media.player?.isPlaying ? "pause" : "play_arrow"
                                            filled: true
                                            color: Theme.accentInk
                                            font.pixelSize: Theme.fsIcon
                                        }
                                        HoverHandler { cursorShape: (media.player?.canTogglePlaying ?? false) ? Qt.PointingHandCursor : Qt.ArrowCursor }
                                        TapHandler { enabled: media.player?.canTogglePlaying ?? false; onTapped: media.player.togglePlaying() }
                                    }
                                    Rectangle {
                                        Layout.preferredWidth: 44
                                        Layout.preferredHeight: 44
                                        radius: 22
                                        color: Theme.surface2
                                        Icon { anchors.centerIn: parent; name: "skip_next"; filled: true }
                                        HoverHandler { cursorShape: (media.player?.canGoNext ?? false) ? Qt.PointingHandCursor : Qt.ArrowCursor }
                                        TapHandler { enabled: media.player?.canGoNext ?? false; onTapped: media.player.next() }
                                    }
                                }
                            }

                            // Notifications: only app names and counts, so nothing private shows while locked.
                            LockCard {
                                id: notifs
                                visible: Prefs.lock.notifications
                                Layout.fillHeight: true
                                spacing: 12
                                readonly property var groups: {
                                    const now = clock.date.getTime()
                                    const by = {}
                                    for (const n of Notifs.all.values) {
                                        const k = n.appName || "Unknown"
                                        const t = Notifs.arrived[n.id] ?? 0
                                        if (!by[k]) by[k] = { app: k, count: 0, last: t, n: n }
                                        by[k].count += 1
                                        if (t >= by[k].last) { by[k].last = t; by[k].n = n }
                                    }
                                    return Object.values(by).sort((a, b) => b.last - a.last).slice(0, 4)
                                        .map(g => ({ app: g.app, count: g.count, ago: Notifs.ago(g.n, now) }))
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { color: Theme.muted; font { family: Theme.font; pixelSize: Theme.fsLabel } Layout.fillWidth: true; text: "Notifications" }
                                    Rectangle {
                                        visible: Notifs.count > 0
                                        Layout.preferredHeight: 20
                                        Layout.preferredWidth: Math.max(20, countText.implicitWidth + 14)
                                        radius: 8
                                        color: Theme.accent
                                        Text {
                                            id: countText
                                            anchors.centerIn: parent
                                            text: Notifs.count
                                            color: Theme.accentInk
                                            font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.DemiBold }
                                        }
                                    }
                                }
                                Text { color: Theme.muted; font { family: Theme.font; pixelSize: Theme.fsLabel }
                                    visible: Notifs.count === 0
                                    text: "No notifications"
                                }
                                Repeater {
                                    model: notifs.groups
                                    Rectangle {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        implicitHeight: 56
                                        radius: 16
                                        color: Theme.surface2
                                        RowLayout {
                                            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                                            spacing: 12
                                            Rectangle {
                                                Layout.preferredWidth: 32
                                                Layout.preferredHeight: 32
                                                radius: 10
                                                color: Theme.border
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: modelData.app.slice(0, 1).toUpperCase()
                                                    color: Theme.textSoft
                                                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                                                }
                                            }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2
                                                Text {
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                    text: modelData.app
                                                    color: Theme.text
                                                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                                                }
                                                Text {
                                                    text: modelData.count + (modelData.count === 1 ? " notification" : " notifications")
                                                    color: Theme.textSoft
                                                    font { family: Theme.font; pixelSize: Theme.fsBody }
                                                }
                                            }
                                            Text { text: modelData.ago; color: Theme.muted; font { family: Theme.font; pixelSize: Theme.fsCaption } }
                                        }
                                    }
                                }
                                Item { Layout.fillHeight: true }
                            }
                        }
                    }
                }

                // Below the panel: suspend, restart, shut down (second click confirms)
                // Only one of them asks for confirmation at a time.
                RowLayout {
                    id: sessionRow
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 28 }
                    spacing: 12
                    function disarm(except) {
                        for (const b of [suspendBtn, rebootBtn, offBtn]) if (b !== except) b.armed = false
                    }
                    SessionButton { id: suspendBtn; size: 44; icon: "bedtime"; label: "Suspend"; confirm: true; onActivated: Session.suspend(); onArmedChanged: if (armed) sessionRow.disarm(suspendBtn) }
                    SessionButton { id: rebootBtn; size: 44; icon: "restart_alt"; label: "Restart"; confirm: true; onActivated: Session.reboot(); onArmedChanged: if (armed) sessionRow.disarm(rebootBtn) }
                    SessionButton { id: offBtn; size: 44; icon: "power_settings_new"; label: "Shut down"; confirm: true; onActivated: Session.shutdown(); onArmedChanged: if (armed) sessionRow.disarm(offBtn) }
                }
            }
        }
    }
}
