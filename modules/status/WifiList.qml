import Quickshell.Networking
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config

// Wi-Fi network list for the quick-settings popup. Tap a network to connect; secured networks
// we have no saved profile for ask for the password inline. Scans only while visible.
ColumnLayout {
    id: root

    readonly property var device: {
        for (const d of Networking.devices.values) if (d.type === DeviceType.Wifi) return d
        return null
    }
    // Connected first, then saved, then by signal.
    readonly property var nets: {
        if (!device) return []
        return device.networks.values.slice().sort((a, b) =>
            (b.connected - a.connected) || (b.known - a.known) || (strength(b) - strength(a)))
    }
    // Name of the network whose password prompt is open.
    property string askFor: ""
    property string failed: ""

    spacing: 4
    onVisibleChanged: {
        if (device) device.scannerEnabled = visible
        if (!visible) { askFor = ""; failed = "" }
    }
    Component.onDestruction: if (device) device.scannerEnabled = false

    function strength(n) {
        const s = n.signalStrength ?? 0
        return s > 1 ? s / 100 : s
    }
    function signalIcon(n) {
        const s = strength(n)
        return s > 0.66 ? "wifi" : (s > 0.33 ? "wifi_2_bar" : "wifi_1_bar")
    }
    function secured(n) { return n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Unknown }
    function activate(n) {
        failed = ""
        if (n.connected) { n.disconnect(); return }
        if (n.known || !secured(n)) { askFor = ""; n.connect(); return }
        askFor = askFor === n.name ? "" : n.name
    }

    Text {
        visible: !root.device
        text: "No Wi-Fi adapter"
        color: Theme.muted
        font { family: Theme.font; pixelSize: Theme.fsLabel }
    }
    Text {
        visible: root.device && !Networking.wifiEnabled
        text: "Wi-Fi is off"
        color: Theme.muted
        font { family: Theme.font; pixelSize: Theme.fsLabel }
    }
    Text {
        visible: root.device && Networking.wifiEnabled && root.nets.length === 0
        text: "Scanning…"
        color: Theme.muted
        font { family: Theme.font; pixelSize: Theme.fsLabel }
    }
    Text {
        visible: root.failed !== ""
        text: root.failed
        color: Theme.error
        font { family: Theme.font; pixelSize: Theme.fsBody }
    }

    Repeater {
        model: Networking.wifiEnabled ? root.nets.slice(0, 8) : []

        ColumnLayout {
            id: row
            required property var modelData
            readonly property bool asking: root.askFor === modelData.name
            readonly property bool busy: modelData.state === ConnectionState.Connecting
            Layout.fillWidth: true
            spacing: 4

            Connections {
                target: row.modelData
                function onConnectionFailed(reason) { root.failed = "Could not connect to " + row.modelData.name }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                radius: 10
                color: hover.hovered ? Theme.surface2 : "transparent"

                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.activate(row.modelData) }

                RowLayout {
                    anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                    spacing: 10
                    Icon {
                        name: root.signalIcon(row.modelData)
                        color: row.modelData.connected ? Theme.accent : Theme.text
                    }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: row.modelData.name
                        color: row.modelData.connected ? Theme.accent : Theme.text
                        font { family: Theme.font; pixelSize: Theme.fsLabel; weight: row.modelData.connected ? Font.DemiBold : Font.Normal }
                    }
                    Text {
                        visible: text !== ""
                        text: row.busy ? "Connecting…" : (row.modelData.connected ? "Connected" : (row.modelData.known ? "Saved" : ""))
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsCaption }
                    }
                    Icon { visible: root.secured(row.modelData); name: "lock"; color: Theme.muted; font.pixelSize: Theme.fsLabel }
                    Icon {
                        visible: row.modelData.known && !row.modelData.connected
                        name: "delete"
                        color: forgetHover.hovered ? Theme.error : Theme.muted
                        font.pixelSize: Theme.fsTitle
                        HoverHandler { id: forgetHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: row.modelData.forget() }
                    }
                }
            }

            // Password prompt
            Rectangle {
                visible: row.asking
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                radius: 10
                color: Theme.surface2
                border { width: 1; color: Theme.accent }

                RowLayout {
                    anchors { fill: parent; leftMargin: 12; rightMargin: 6 }
                    spacing: 8
                    TextInput {
                        id: psk
                        Layout.fillWidth: true
                        echoMode: TextInput.Password
                        color: Theme.text
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.bg
                        clip: true
                        font { family: Theme.font; pixelSize: Theme.fsLabel }
                        onVisibleChanged: if (visible) { text = ""; forceActiveFocus() }
                        Keys.onEscapePressed: root.askFor = ""
                        Keys.onReturnPressed: submit()
                        Keys.onEnterPressed: submit()
                        function submit() {
                            if (text === "") return
                            row.modelData.connectWithPsk(text)
                            text = ""
                            root.askFor = ""
                        }
                        Text {
                            visible: psk.text === ""
                            text: "Password"
                            color: Theme.muted
                            font: psk.font
                        }
                    }
                    Rectangle {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        radius: 8
                        color: Theme.accent
                        Icon { anchors.centerIn: parent; name: "arrow_forward"; color: Theme.accentInk; font.pixelSize: Theme.fsTitle }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: psk.submit() }
                    }
                }
            }
        }
    }
}
