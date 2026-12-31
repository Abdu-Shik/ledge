import Quickshell
import Quickshell.Networking
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config

// Wi-Fi networks for quick settings. Click a network to connect, or the connected one to
// disconnect; a secured network without a saved profile asks for its password below its row.
// Scans only while visible.
Card {
    id: root

    readonly property var device: {
        for (const d of Networking.devices.values) if (d.type === DeviceType.Wifi) return d
        return null
    }
    // Connected first, then saved, then by signal bars (not exact strength, so rows stay put).
    readonly property var nets: {
        if (!device) return []
        return device.networks.values.slice().sort((a, b) =>
            (b.connected - a.connected) || (b.known - a.known) || (bars(b) - bars(a)) || a.name.localeCompare(b.name))
    }
    property string askFor: ""      // network whose password prompt is open
    property string failed: ""      // network that did not connect
    readonly property string note: !device ? "No Wi-Fi adapter"
        : !Networking.wifiEnabled ? "Turn Wi-Fi on to see networks."
        : nets.length === 0 ? "Looking for networks…" : ""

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
        return ["wifi_1_bar", "wifi_2_bar", "wifi"][bars(n)]
    }
    function bars(n) { const s = strength(n); return s > 0.66 ? 2 : s > 0.33 ? 1 : 0 }
    function secured(n) { return n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Unknown }
    function activate(n) {
        failed = ""
        if (n.connected) { n.disconnect(); return }
        if (n.known || !secured(n)) { askFor = ""; n.connect(); return }
        askFor = askFor === n.name ? "" : n.name
    }

    Text {
        visible: root.note !== ""
        Layout.fillWidth: true
        Layout.preferredHeight: 76
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: root.note
        color: Theme.muted
        font { family: Theme.font; pixelSize: Theme.fsLabel }
    }

    Repeater {
        // Keeps a row (and a half-typed password in it) when the list around it changes.
        model: ScriptModel { values: root.note === "" ? root.nets.filter((n, i) => i < 8 || n.name === root.askFor) : [] }

        ColumnLayout {
            id: row
            required property var modelData
            readonly property bool asking: root.askFor === modelData.name
            readonly property bool busy: modelData.state === ConnectionState.Connecting
            readonly property bool didFail: root.failed === modelData.name && !busy && !modelData.connected
            Layout.fillWidth: true
            spacing: 0

            Connections {
                target: row.modelData
                function onConnectionFailed(reason) { root.failed = row.modelData.name }
            }

            ListRow {
                icon: root.signalIcon(row.modelData)
                title: row.modelData.name
                subtitle: row.busy ? "Connecting…"
                    : row.modelData.connected ? "Connected"
                    : row.didFail ? "Could not connect"
                    : row.modelData.known ? "Saved"
                    : root.secured(row.modelData) ? "Needs a password" : "Open network"
                subtitleColor: row.didFail ? Theme.error : Theme.muted
                mark: row.modelData.connected ? "check" : !row.modelData.known && root.secured(row.modelData) ? "lock" : ""
                removable: row.modelData.known && !row.modelData.connected
                onActivated: root.activate(row.modelData)
                onRemoved: row.modelData.forget()
            }

            // Password prompt
            RowLayout {
                visible: row.asking
                Layout.fillWidth: true
                Layout.leftMargin: 52
                Layout.rightMargin: 14
                Layout.topMargin: 2
                Layout.bottomMargin: 14
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    radius: 14
                    color: Theme.bg
                    border { width: psk.activeFocus ? 2 : 1; color: psk.activeFocus ? Theme.accent : Theme.dim }
                    TextInput {
                        id: psk
                        anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: TextInput.Password
                        color: Theme.text
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.accentInk
                        clip: true
                        font { family: Theme.font; pixelSize: Theme.fsLead }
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
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Password"
                            color: Theme.muted
                            font: psk.font
                        }
                    }
                }
                Rectangle {
                    Layout.preferredWidth: joinText.implicitWidth + 40
                    Layout.preferredHeight: 44
                    radius: 14
                    color: Theme.accent
                    opacity: psk.text === "" ? 0.5 : 1
                    Text {
                        id: joinText
                        anchors.centerIn: parent
                        text: "Join"
                        color: Theme.accentInk
                        font { family: Theme.font; pixelSize: Theme.fsLead; weight: Font.DemiBold }
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: psk.submit() }
                }
            }
        }
    }
}
