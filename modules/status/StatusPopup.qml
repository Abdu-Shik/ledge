import Quickshell
import Quickshell.Services.UPower
import Quickshell.Networking
import Quickshell.Bluetooth
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// Quick settings, one column (design: canvas page "v7 — Right island", option A). The Wi-Fi,
// Bluetooth and Sound rows open their page in place of the column; the power button opens
// PowerPage. Popups.detail says which page shows.
ColumnLayout {
    id: root
    width: parent.width
    spacing: 12

    readonly property string page: ["wifi", "bluetooth", "sound", "power"].includes(Popups.detail) ? Popups.detail : ""
    readonly property bool listPage: page !== "" && page !== "power"
    // Whether the popup is open. It stays laid out (just transparent) while closed, so its own
    // `visible` does not change.
    property bool shown: true
    // Output this popup belongs to; the brightness slider acts on it.
    property string screenName: ""
    // Tallest a list page may get before it scrolls.
    property real maxPageHeight: 800
    // Back to the main column whenever the popup closes; this also stops Wi-Fi scans and Bluetooth
    // discovery, which run only while their page is open.
    onShownChanged: if (!shown) Popups.detail = ""

    readonly property var wifiNet: {
        for (const d of Networking.devices.values) {
            if (!d.networks) continue
            const n = d.networks.values.find(n => n.connected)
            if (n) return n
        }
        return null
    }
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property string btText: {
        if (!adapter) return "No adapter"
        if (!adapter.enabled) return "Off"
        const c = Bt.connected
        if (c.length === 0) return "Nothing connected"
        if (c.length > 1) return c.length + " connected"
        return c[0].name + (c[0].batteryAvailable ? ", " + Bt.battery(c[0]) : "")
    }

    component Divider: Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: 1
        height: 26
        color: Theme.track
    }
    component Gap: Item { width: 12; height: 1 }

    // Main column ------------------------------------------------------------------------------
    ColumnLayout {
        visible: root.page === ""
        Layout.fillWidth: true
        spacing: 8

        VolumeSlider { Layout.fillWidth: true; node: Sound.sink }
        FillSlider {
            readonly property real now: Brightness.levels[root.screenName] ?? 0
            visible: Brightness.outputs[root.screenName] !== undefined
            Layout.fillWidth: true
            icon: now < 0.5 ? "brightness_5" : "brightness_7"
            value: now
            onMoved: v => Brightness.set(root.screenName, v)
            onScrolled: d => Brightness.set(root.screenName, now + d * 0.05)
        }
    }

    Card {
        visible: root.page === ""
        ListRow {
            icon: Networking.wifiEnabled ? "wifi" : "wifi_off"
            title: "Wi-Fi"
            subtitle: !Networking.wifiEnabled ? "Off" : (root.wifiNet?.name ?? "Not connected")
            chevron: true
            onActivated: Popups.detail = "wifi"
            Divider {}
            Gap {}
            PageSwitch { on: Networking.wifiEnabled; onToggled: Networking.wifiEnabled = !Networking.wifiEnabled }
            Gap { width: 14 }
        }
        ListRow {
            icon: !root.adapter?.enabled ? "bluetooth_disabled" : Bt.connected.length > 0 ? "bluetooth_connected" : "bluetooth"
            title: "Bluetooth"
            subtitle: root.btText
            chevron: true
            onActivated: Popups.detail = "bluetooth"
            Divider {}
            Gap {}
            PageSwitch {
                enabled: root.adapter !== null
                on: root.adapter?.enabled ?? false
                onToggled: root.adapter.enabled = !root.adapter.enabled
            }
            Gap { width: 14 }
        }
        ListRow {
            icon: Sound.icon(Sound.sink)
            title: "Sound"
            subtitle: Sound.label(Sound.sink) + (Sound.streams.length > 0 ? " · " + Sound.streams.length + " playing" : "")
            chevron: true
            onActivated: Popups.detail = "sound"
        }
    }

    Card {
        visible: root.page === ""
        pad: 14
        spacing: 14

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            QuickToggle {
                icon: Notifs.quiet ? "notifications_off" : "notifications"
                label: "Quiet"
                on: Notifs.quiet
                onToggled: Notifs.dnd = !Notifs.dnd
            }
            QuickToggle {
                icon: "nightlight"
                label: "Night light"
                on: NightLight.on
                onToggled: NightLight.toggle()
            }
            QuickToggle {
                icon: "coffee"
                label: "Stay awake"
                on: Idle.paused
                onToggled: Idle.toggle()
            }
            QuickToggle {
                readonly property int profile: PowerProfiles.profile
                icon: "speed"
                label: profile === PowerProfile.Performance ? "Fast" : profile === PowerProfile.PowerSaver ? "Saver" : "Balanced"
                on: profile !== PowerProfile.Balanced
                onToggled: PowerProfiles.profile = profile === PowerProfile.PowerSaver ? PowerProfile.Balanced
                    : profile === PowerProfile.Balanced && PowerProfiles.hasPerformanceProfile ? PowerProfile.Performance
                    : PowerProfile.PowerSaver
            }
        }

        // Warmth, only while night light is on
        FillSlider {
            visible: NightLight.on
            Layout.fillWidth: true
            icon: "nightlight"
            fill: "#f2b46a"
            ink: Theme.attentionInk
            // Right = warmer; the same 2500–6000 K range as Settings › Appearance.
            value: (6000 - NightLight.temperature) / 3500
            text: NightLight.temperature + " K"
            function put(v) { Prefs.nightLight.temperature = Math.max(2500, Math.min(6000, Math.round((6000 - v * 3500) / 100) * 100)) }
            onMoved: v => put(v)
            onScrolled: d => put(value + d / 35)
        }
        // Why something is on, or until when, if the icons above cannot say it.
        Text {
            id: why
            Layout.fillWidth: true
            leftPadding: 4
            visible: text !== ""
            wrapMode: Text.WordWrap
            text: {
                const out = []
                if (NightLight.on) out.push("Warmth" + (NightLight.scheduled ? " · on until " + NightLight.clock(NightLight.to) : ""))
                if (Notifs.dnd && Notifs.dndUntil > 0) out.push("Quiet until " + Qt.formatTime(new Date(Notifs.dndUntil), "HH:mm"))
                else if (!Notifs.dnd && Notifs.quietForShare) out.push("Quiet while you share the screen")
                else if (!Notifs.dnd && Notifs.quietForFullscreen) out.push("Quiet while an app is fullscreen")
                if (Idle.paused && !Idle.keepAwake) out.push("Staying awake: " + Idle.pausedBy)
                return out.join("\n")
            }
            color: Theme.muted
            font { family: Theme.font; pixelSize: Theme.fsLabel }
        }
    }

    TrayRow {
        visible: root.page === "" && items.length > 0
        Layout.fillWidth: true
    }

    // Footer: battery, settings, lock, power
    RowLayout {
        id: footer
        visible: root.page === ""
        Layout.fillWidth: true
        spacing: 8

        readonly property var bat: UPower.displayDevice
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            spacing: 1
            Text {
                visible: footer.bat?.isPresent ?? false
                text: Math.round(footer.bat?.percentage <= 1 ? footer.bat.percentage * 100 : (footer.bat?.percentage ?? 0)) + "%"
                color: Theme.text
                font { family: Theme.font; pixelSize: Theme.fsLead; weight: Font.DemiBold }
            }
            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: {
                    if (!footer.bat?.isPresent) return ""
                    const secs = UPower.onBattery ? footer.bat.timeToEmpty : footer.bat.timeToFull
                    if (!(secs > 0)) return UPower.onBattery ? "On battery" : "Plugged in"
                    const h = Math.floor(secs / 3600), m = Math.floor((secs % 3600) / 60)
                    return (h > 0 ? h + " h " : "") + m + " min " + (UPower.onBattery ? "left" : "to full")
                }
                color: Theme.muted
                font { family: Theme.font; pixelSize: Theme.fsLabel }
            }
        }
        SessionButton { size: 44; iconSize: 20; icon: "settings"; label: "Settings"; onActivated: Popups.toggleSettings("") }
        SessionButton { size: 44; iconSize: 20; icon: "lock"; label: "Lock"; onActivated: Session.lock() }
        SessionButton { size: 44; iconSize: 20; icon: "power_settings_new"; label: "Power menu"; onActivated: Popups.detail = "power" }
    }

    // Wi-Fi / Bluetooth / Sound page -------------------------------------------------------------
    PageHeader {
        visible: root.listPage
        title: ({ wifi: "Wi-Fi", bluetooth: "Bluetooth", sound: "Sound" })[root.page] ?? ""
        switchable: root.page !== "sound"
        switchEnabled: root.page === "wifi" || root.adapter !== null
        on: root.page === "wifi" ? Networking.wifiEnabled : (root.adapter?.enabled ?? false)
        onBack: Popups.detail = ""
        onToggled: {
            if (root.page === "wifi") Networking.wifiEnabled = !Networking.wifiEnabled
            else root.adapter.enabled = !root.adapter.enabled
        }
    }
    Flickable {
        id: scroll
        visible: root.listPage
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(contentHeight, root.maxPageHeight)
        contentHeight: pages.implicitHeight
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        onVisibleChanged: contentY = 0

        ColumnLayout {
            id: pages
            width: scroll.width
            spacing: 12
            WifiList { visible: root.page === "wifi" }
            BluetoothList { visible: root.page === "bluetooth"; Layout.fillWidth: true }
            SoundPage { visible: root.page === "sound"; Layout.fillWidth: true }
            MoreButton { visible: root.page === "wifi"; label: "Hidden networks, VPN and more"; page: "network" }
            MoreButton { visible: root.page === "bluetooth"; label: "Bluetooth settings"; page: "bluetooth" }
        }
    }

    // Suspend / log out / restart / shut down, with countdown and blockers.
    PowerPage { visible: root.page === "power" }
}
