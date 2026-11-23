import Quickshell
import Quickshell.Networking
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.services

// Settings › Network: airplane mode, Wi-Fi networks (join, password, forget), hidden networks,
// wired, VPN and the active connection's details. Talks to NetworkManager (Quickshell.Networking,
// plus nmcli through Net for what that does not cover).
SettingsPage {
    id: page
    title: "Network"
    description: "Wi-Fi, wired, VPN and connection details. Talks to NetworkManager."

    readonly property var device: Net.wifiDevice
    // Connected first, then saved, then by signal.
    readonly property var nets: {
        if (!device) return []
        return device.networks.values.filter(n => n.name).sort((a, b) =>
            (b.connected - a.connected) || (b.known - a.known) || (strength(b) - strength(a)))
    }
    // Network whose password field is open, and the last connection error.
    property string askFor: ""
    property string failed: ""
    property bool otherOpen: false

    // Scan only while this page is on screen.
    readonly property bool scanning: visible && Networking.wifiEnabled && device !== null
    onScanningChanged: if (device) device.scannerEnabled = scanning
    Component.onCompleted: { if (device) device.scannerEnabled = scanning; Net.refresh() }
    Component.onDestruction: if (device) device.scannerEnabled = false

    function strength(n) {
        const s = n.signalStrength ?? 0
        return s > 1 ? s / 100 : s
    }
    function signalWord(n) {
        const s = strength(n)
        return s > 0.75 ? "Strong" : s > 0.5 ? "Good" : s > 0.3 ? "Fair" : "Weak"
    }
    function secured(n) { return n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Unknown }
    function securityText(n) {
        switch (n.security) {
        case WifiSecurityType.Wpa3SuiteB192: return "WPA3 Enterprise"
        case WifiSecurityType.Sae: return "WPA3"
        case WifiSecurityType.Wpa2Eap: return "WPA2 Enterprise"
        case WifiSecurityType.Wpa2Psk: return "WPA2"
        case WifiSecurityType.WpaEap: return "WPA Enterprise"
        case WifiSecurityType.WpaPsk: return "WPA"
        case WifiSecurityType.StaticWep:
        case WifiSecurityType.DynamicWep: return "WEP"
        case WifiSecurityType.Leap: return "LEAP"
        case WifiSecurityType.Owe: return "Enhanced open"
        case WifiSecurityType.Open: return "Open"
        default: return "Wi-Fi"
        }
    }
    function stateText(n) {
        if (n.state === ConnectionState.Connecting) return " · Connecting…"
        if (n.state === ConnectionState.Disconnecting) return " · Disconnecting…"
        return n.connected ? " · Connected" : n.known ? " · Saved" : ""
    }
    function activate(n) {
        failed = ""
        if (n.connected) { Net.expectDrop(); n.disconnect(); return }
        if (n.known || !secured(n)) { askFor = ""; n.connect(); return }
        askFor = askFor === n.name ? "" : n.name
    }

    // Read-only value chip ("192.168.1.24").
    component Value: Rectangle {
        property alias text: valueText.text
        Layout.maximumWidth: 250
        implicitWidth: valueText.implicitWidth + 24
        implicitHeight: 30
        radius: 9
        color: Theme.surface2
        Text {
            id: valueText
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            color: Theme.textSoft
            font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.Medium }
        }
    }
    component Meta: Text {
        color: Theme.muted
        font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.Medium }
    }

    SettingHeading { text: "Connection" }

    SettingRow {
        label: "Airplane mode"
        description: "Turns off Wi-Fi and Bluetooth together."
        Switch {
            on: Net.airplane
            onToggled: Net.setAirplane(!on)
        }
    }

    SettingRow {
        label: "Wi-Fi"
        description: !Networking.wifiHardwareEnabled ? "Blocked by the hardware switch."
            : "Scans only while this page or the quick-settings popup is open."
        Switch {
            on: Networking.wifiEnabled
            onToggled: {
                if (on) Net.expectDrop()
                Networking.wifiEnabled = !on
            }
        }
    }

    SettingHeading { text: "Networks" }

    SettingRow {
        visible: !page.device || !Networking.wifiEnabled || page.nets.length === 0
        label: !page.device ? "No Wi-Fi adapter" : !Networking.wifiEnabled ? "Wi-Fi is off" : "Scanning…"
    }

    Text {
        visible: page.failed !== ""
        Layout.fillWidth: true
        Layout.leftMargin: 2
        wrapMode: Text.Wrap
        text: page.failed
        color: Theme.error
        font { family: Theme.font; pixelSize: Theme.fsBody }
    }

    Repeater {
        model: Networking.wifiEnabled ? page.nets.slice(0, 12) : []

        SettingRow {
            id: net
            required property var modelData
            readonly property bool asking: page.askFor === modelData.name
            dot: modelData.connected ? Theme.accent : Theme.dim
            label: modelData.name
            description: page.securityText(modelData) + page.stateText(modelData)

            Connections {
                target: net.modelData
                function onConnectionFailed(reason) {
                    page.failed = "Could not connect to " + net.modelData.name
                        + (reason === ConnectionFailReason.NoSecrets ? ": wrong or missing password." : ".")
                }
            }

            TextBox {
                id: psk
                visible: net.asking
                password: true
                placeholder: "Password"
                onVisibleChanged: if (visible) { text = ""; focusInput() }
                onAccepted: submit()
                onCancelled: page.askFor = ""
                function submit() {
                    if (text === "") return
                    net.modelData.connectWithPsk(text)
                    text = ""
                    page.askFor = ""
                }
            }
            Meta { visible: !net.asking; text: page.signalWord(net.modelData) }
            PillButton {
                visible: net.modelData.known && !net.modelData.connected && !net.asking
                text: "Forget"
                onActivated: net.modelData.forget()
            }
            PillButton {
                text: net.asking ? "Join" : net.modelData.connected ? "Disconnect" : net.modelData.known ? "Connect" : "Join"
                onActivated: net.asking ? psk.submit() : page.activate(net.modelData)
            }
        }
    }

    SettingRow {
        visible: !!page.device && Networking.wifiEnabled
        label: "Other network"
        description: Net.joinError !== "" ? Net.joinError : Net.joining ? "Joining…" : "Hidden SSID or manual entry."

        TextBox {
            id: ssid
            visible: page.otherOpen
            implicitWidth: 150
            placeholder: "Network name"
            onAccepted: otherPsk.focusInput()
            onCancelled: page.otherOpen = false
        }
        TextBox {
            id: otherPsk
            visible: page.otherOpen
            implicitWidth: 150
            password: true
            placeholder: "Password (if any)"
            onAccepted: join()
            onCancelled: page.otherOpen = false
            function join() {
                if (ssid.text.trim() === "") { ssid.focusInput(); return }
                Net.joinHidden(ssid.text.trim(), text)
                ssid.text = ""
                text = ""
                page.otherOpen = false
            }
        }
        PillButton {
            text: page.otherOpen ? "Join" : "Join…"
            onActivated: {
                if (page.otherOpen) { otherPsk.join(); return }
                Net.joinError = ""
                page.otherOpen = true
                ssid.focusInput()
            }
        }
    }

    SettingHeading { text: "Wired and VPN" }

    Repeater {
        model: Net.wiredDevices

        SettingRow {
            id: wired
            required property var modelData
            dot: modelData.connected ? Theme.accent : Theme.dim
            label: "Ethernet"
            description: modelData.name + (!modelData.hasLink ? " · cable unplugged"
                : modelData.connected ? " · Connected" : " · cable plugged in")
            Meta {
                visible: wired.modelData.connected && wired.modelData.linkSpeed > 0
                text: wired.modelData.linkSpeed >= 1000 ? (wired.modelData.linkSpeed / 1000) + " Gb/s" : wired.modelData.linkSpeed + " Mb/s"
            }
            PillButton {
                visible: wired.modelData.hasLink
                text: wired.modelData.connected ? "Disconnect" : "Connect"
                onActivated: {
                    if (wired.modelData.connected) { Net.expectDrop(); wired.modelData.disconnect() }
                    else Quickshell.execDetached(["nmcli", "device", "connect", wired.modelData.name])
                }
            }
        }
    }

    SettingRow {
        visible: Net.vpns.length === 0
        label: "VPN"
        description: "No VPN or WireGuard profiles in NetworkManager. Add one with Advanced › Open editor."
    }

    Repeater {
        model: Net.vpns

        SettingRow {
            id: vpn
            required property var modelData
            label: Net.vpns.length === 1 ? "VPN" : modelData.name
            description: "Uses the " + modelData.name + (modelData.type === "wireguard" ? " WireGuard" : " VPN") + " profile."
            Switch {
                on: vpn.modelData.active
                onToggled: Net.setVpn(vpn.modelData.uuid, !on)
            }
        }
    }

    Text {
        visible: Net.vpnError !== ""
        Layout.fillWidth: true
        Layout.leftMargin: 2
        wrapMode: Text.Wrap
        text: "VPN: " + Net.vpnError
        color: Theme.error
        font { family: Theme.font; pixelSize: Theme.fsBody }
    }

    SettingHeading { text: "Details" }

    SettingRow {
        label: "IP address"
        description: Net.activeDevice ? "Of the active connection (" + Net.activeDevice.name + ")." : "Not connected."
        Value { visible: Net.ip !== ""; text: Net.ip }
        PillButton {
            visible: Net.ip !== ""
            text: copied.running ? "Copied" : "Copy"
            onActivated: {
                Quickshell.execDetached(["wl-copy", Net.ip.split(", ")[0]])
                copied.restart()
            }
            Timer { id: copied; interval: 1500 }
        }
    }

    SettingRow {
        visible: Net.dns !== ""
        label: "DNS"
        Value { text: Net.dns }
    }

    SettingRow {
        label: "Advanced"
        description: "Static IP, proxy, custom DNS."
        PillButton {
            text: "Open editor"
            onActivated: {
                Quickshell.execDetached(["nm-connection-editor"])
                Popups.close()
            }
        }
    }

    SettingHeading { text: "Shell" }

    SettingRow {
        label: "Notify when the connection drops"
        description: "One toast per drop, not per retry."
        Switch {
            on: Prefs.network.notifyDrop
            onToggled: Prefs.network.notifyDrop = !on
        }
    }
}
