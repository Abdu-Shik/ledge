pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Bluetooth
import QtQuick
import qs.config

// NetworkManager extras that Quickshell.Networking does not expose: the active connection's
// address and DNS, VPN / WireGuard profiles, joining a hidden network, airplane mode, and the
// "connection dropped" toast (Settings › Network). Loaded at startup from shell.qml.
Singleton {
    id: root

    readonly property var wifiDevice: {
        for (const d of Networking.devices.values) if (d.type === DeviceType.Wifi) return d
        return null
    }
    readonly property var wiredDevices: Networking.devices.values.filter(d => d.type === DeviceType.Wired)
    // The device carrying traffic: wired wins over Wi-Fi, as NetworkManager routes it.
    readonly property var activeDevice: {
        for (const d of wiredDevices) if (d.connected) return d
        return wifiDevice?.connected ? wifiDevice : null
    }
    readonly property bool online: activeDevice !== null

    // --- Airplane mode: Wi-Fi and Bluetooth off together ------------------------------------
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool airplane: !Networking.wifiEnabled && !(btAdapter?.enabled ?? false)
    function setAirplane(on) {
        expectDrop()
        Networking.wifiEnabled = !on
        if (btAdapter) btAdapter.enabled = !on
    }

    // --- Address and DNS of the active connection --------------------------------------------
    property string ip: ""
    property string dns: ""
    function refresh() {
        details.running = false
        if (!activeDevice) { ip = ""; dns = ""; return }
        details.command = ["nmcli", "-g", "IP4.ADDRESS,IP4.DNS", "device", "show", activeDevice.name]
        details.running = true
        vpnList.running = true
    }
    onActiveDeviceChanged: refresh()
    Connections {
        target: root.activeDevice
        function onConnectedChanged() { root.refresh() }
    }
    Process {
        id: details
        stdout: StdioCollector {
            // Two lines: the addresses ("192.168.1.24/24 | …"), then the DNS servers.
            onStreamFinished: {
                const lines = text.split("\n")
                root.ip = (lines[0] ?? "").split(" | ").filter(s => s).map(s => s.replace(/\/\d+$/, "")).join(", ")
                root.dns = (lines[1] ?? "").split(" | ").filter(s => s).join(", ")
            }
        }
    }

    // --- VPN and WireGuard profiles ---------------------------------------------------------
    // [{ name, uuid, type: "wireguard" | "vpn", active }]
    property var vpns: []
    property string vpnError: ""
    function refreshVpns() { vpnList.running = true }
    // nmcli -t fields are ':'-separated; a ':' or '\' inside a field comes escaped with '\'.
    function splitTerse(line) {
        const out = [""]
        for (let i = 0; i < line.length; i++) {
            const c = line[i]
            if (c === "\\" && i + 1 < line.length) out[out.length - 1] += line[++i]
            else if (c === ":") out.push("")
            else out[out.length - 1] += c
        }
        return out
    }
    function setVpn(uuid, on) {
        vpnError = ""
        vpnToggle.command = ["nmcli", "connection", on ? "up" : "down", "uuid", uuid]
        vpnToggle.running = true
    }
    Process {
        id: vpnList
        command: ["nmcli", "-t", "-f", "NAME,UUID,TYPE,ACTIVE", "connection", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = []
                for (const line of text.split("\n")) {
                    if (!line) continue
                    const f = root.splitTerse(line)
                    if (f.length < 4 || (f[2] !== "wireguard" && f[2] !== "vpn")) continue
                    out.push({ name: f[0], uuid: f[1], type: f[2], active: f[3] === "yes" })
                }
                root.vpns = out
            }
        }
    }
    Process {
        id: vpnToggle
        stderr: StdioCollector { id: vpnErr }
        onExited: code => {
            if (code !== 0) root.vpnError = vpnErr.text.trim().split("\n").pop().replace(/^Error: /, "")
            vpnList.running = true
        }
    }

    // --- Hidden network ---------------------------------------------------------------------
    // The password goes to nmcli on stdin (passwd-file), never on the command line.
    property bool joining: false
    property string joinError: ""
    property string pendingPsk: ""
    function joinHidden(ssid, psk) {
        if (!ssid || joining) return
        joinError = ""
        pendingPsk = psk
        joinProc.command = ["sh", "-c",
            'nmcli connection add type wifi con-name "$1" ssid "$1" wifi.hidden yes ${2:+wifi-sec.key-mgmt wpa-psk} >/dev/null || exit 1\n'
            + 'nmcli --wait 30 connection up id "$1" passwd-file /dev/stdin && exit 0\n'
            + 'nmcli connection delete id "$1" >/dev/null 2>&1; exit 1',
            "_", ssid, psk ? "1" : ""]
        joining = true
        joinProc.stdinEnabled = true
        joinProc.running = true
    }
    Process {
        id: joinProc
        onStarted: {
            if (root.pendingPsk) write("802-11-wireless-security.psk:" + root.pendingPsk + "\n")
            root.pendingPsk = ""
            stdinEnabled = false
        }
        stderr: StdioCollector { id: joinErr }
        onExited: code => {
            root.joining = false
            if (code !== 0) root.joinError = joinErr.text.trim().split("\n").pop().replace(/^Error: /, "") || "Could not join the network"
        }
    }

    // --- Connection dropped toast ------------------------------------------------------------
    // One toast per drop: it fires 4 s after the last connection goes away (so a quick roam or
    // reconnect stays silent) and not again until we are back online. Drops the user caused
    // (Disconnect, Wi-Fi off, airplane mode) call expectDrop() first and stay silent.
    property double quietUntil: 0
    function expectDrop() { quietUntil = Date.now() + 6000 }
    property bool notified: false
    onOnlineChanged: {
        if (online) { notified = false; dropTimer.stop(); refreshVpns() }
        else if (Date.now() > quietUntil) dropTimer.restart()
    }
    Timer {
        id: dropTimer
        interval: 4000
        onTriggered: {
            if (root.online || root.notified || !Prefs.network.notifyDrop || Date.now() < root.quietUntil) return
            root.notified = true
            Quickshell.execDetached(["notify-send", "-a", "Network", "-i", "network-offline",
                "Connection lost", "Reconnecting when a known network is in range."])
        }
    }

    Component.onCompleted: { refresh(); refreshVpns() }
}
