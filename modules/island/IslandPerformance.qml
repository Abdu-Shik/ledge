import Quickshell.Services.UPower
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// Performance tab: concentric rings (CPU outside, GPU, memory inside), stat tiles,
// storage as 24 segments, network as a rolling bar trace, battery.
Item {
    id: root
    width: parent.width
    implicitHeight: row.implicitHeight

    function bytes(n) {
        const u = ["B", "KB", "MB", "GB", "TB"]
        let i = 0
        while (n >= 1024 && i < u.length - 1) { n /= 1024; i++ }
        return n.toFixed(i >= 3 ? 1 : 0) + " " + u[i]
    }
    function pct(f) { return Math.round(f * 100) + "%" }

    // Poll only while this tab is on screen.
    Binding { target: SystemStats; property: "active"; value: root.visible }

    RowLayout {
        id: row
        width: parent.width
        spacing: 8

        // Rings
        Tile {
            Layout.preferredWidth: 200
            Layout.fillHeight: true
            Layout.minimumHeight: 200
            Item {
            anchors.centerIn: parent
            width: 168
            height: 168
            RingGauge { anchors.fill: parent; value: SystemStats.cpu; color: Theme.accent }
            RingGauge { anchors { fill: parent; margins: 18 } value: SystemStats.gpu; color: Theme.text }
            RingGauge { anchors { fill: parent; margins: 36 } value: SystemStats.mem; color: "#6b7280" }
            Column {
                anchors.centerIn: parent
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: SystemStats.cpuTemp > 0 ? Math.round(SystemStats.cpuTemp) + "°" : "–"
                    color: SystemStats.cpuTemp > 85 ? Theme.attention : Theme.text
                    font { family: Theme.fontNum; pixelSize: 26; weight: Font.Medium }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "CPU temp"
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fsCaption }
                }
            }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                StatTile {
                    Layout.fillWidth: true; Layout.preferredWidth: 1
                    dot: Theme.accent; label: "CPU"; value: root.pct(SystemStats.cpu)
                    sub: SystemStats.cpuFreq > 0 ? SystemStats.cpuFreq.toFixed(1) + " GHz" : ""
                }
                StatTile {
                    Layout.fillWidth: true; Layout.preferredWidth: 1
                    dot: Theme.text; label: "GPU"; value: root.pct(SystemStats.gpu)
                    sub: SystemStats.gpuTemp > 0 ? Math.round(SystemStats.gpuTemp) + "°C" : ""
                }
                StatTile {
                    Layout.fillWidth: true; Layout.preferredWidth: 1
                    dot: "#6b7280"; label: "Memory"; value: root.pct(SystemStats.mem)
                    sub: root.bytes(SystemStats.memUsed) + " / " + root.bytes(SystemStats.memTotal)
                }
            }

            // Storage
            Tile {
                Layout.fillWidth: true
                Layout.preferredHeight: storage.implicitHeight + 24
            ColumnLayout {
                id: storage
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "Storage · all disks"; color: Theme.muted; font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.DemiBold } }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: root.bytes(SystemStats.diskUsed) + " / " + root.bytes(SystemStats.diskTotal)
                        color: Theme.text
                        font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.Medium }
                    }
                }
                Row {
                    Layout.fillWidth: true
                    spacing: 3
                    Repeater {
                        model: 24
                        Rectangle {
                            required property int index
                            width: (parent.width - 23 * 3) / 24
                            height: 12
                            radius: 3
                            color: index < Math.round(SystemStats.disk * 24)
                                ? (SystemStats.disk > 0.9 ? Theme.attention : Theme.accent) : Theme.track
                        }
                    }
                }
            }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                // Network
                Tile {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 72
                    ColumnLayout {
                        anchors { fill: parent; margins: 12 }
                        spacing: 6
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: "↓ " + root.bytes(SystemStats.netDown) + "/s"; color: Theme.text; font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.Medium } }
                            Item { Layout.fillWidth: true }
                            Text { text: "↑ " + root.bytes(SystemStats.netUp) + "/s"; color: Theme.muted; font { family: Theme.fontNum; pixelSize: Theme.fsBody; weight: Font.Medium } }
                        }
                        Item {
                            id: trace
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            readonly property int bars: 28
                            readonly property real peak: Math.max(256 * 1024, ...SystemStats.downHistory)
                            Row {
                                anchors.fill: parent
                                spacing: 2
                                Repeater {
                                    model: trace.bars
                                    Item {
                                        required property int index
                                        readonly property var hist: SystemStats.downHistory
                                        readonly property int k: hist.length - trace.bars + index
                                        width: (parent.width - (trace.bars - 1) * 2) / trace.bars
                                        height: parent.height
                                        Rectangle {
                                            anchors.bottom: parent.bottom
                                            width: parent.width
                                            height: Math.max(2, (parent.k >= 0 ? parent.hist[parent.k] / trace.peak : 0) * parent.height)
                                            radius: 1
                                            color: parent.index === trace.bars - 1 ? Theme.accent : "#4a4f59"
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Battery
                Tile {
                    readonly property var dev: UPower.displayDevice
                    readonly property real level: dev ? (dev.percentage <= 1 ? dev.percentage : dev.percentage / 100) : 0
                    visible: dev && dev.isPresent
                    Layout.preferredWidth: 96
                    Layout.preferredHeight: 72
                    ColumnLayout {
                        anchors { fill: parent; margins: 12 }
                        Text { text: "Battery"; color: Theme.muted; font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.DemiBold } }
                        Text { text: root.pct(parent.parent.level); color: Theme.text; font { family: Theme.fontNum; pixelSize: 20; weight: Font.Medium } }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 4
                            radius: 2
                            color: Theme.track
                            Rectangle {
                                width: parent.width * parent.parent.parent.level
                                height: parent.height
                                radius: 2
                                color: parent.parent.parent.level < 0.2 && UPower.onBattery ? Theme.attention : Theme.accent
                            }
                        }
                    }
                }
            }
        }
    }
}
