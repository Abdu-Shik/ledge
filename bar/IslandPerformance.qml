import Quickshell.Services.UPower
import QtQuick
import QtQuick.Layouts

// Performance tab: CPU / GPU sparklines, memory, storage, network, battery.
ColumnLayout {
    id: root
    width: parent.width
    spacing: 10

    function bytes(n) {
        const u = ["B", "KB", "MB", "GB", "TB"]
        let i = 0
        while (n >= 1024 && i < u.length - 1) { n /= 1024; i++ }
        return n.toFixed(i >= 3 ? 1 : 0) + " " + u[i]
    }
    function pct(f) { return Math.round(f * 100) + "%" }

    // Poll only while this tab is on screen.
    Binding { target: SystemStats; property: "active"; value: root.visible }

    // CPU + GPU
    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Repeater {
            model: [
                { name: "CPU", icon: "memory", usage: SystemStats.cpu, temp: SystemStats.cpuTemp, hist: SystemStats.cpuHistory },
                { name: "GPU", icon: "developer_board", usage: SystemStats.gpu, temp: SystemStats.gpuTemp, hist: SystemStats.gpuHistory }
            ]
            Rectangle {
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.preferredHeight: 104
                radius: 18
                color: Theme.surface
                clip: true

                Sparkline {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: 52
                    values: parent.modelData.hist
                }
                RowLayout {
                    anchors { top: parent.top; left: parent.left; right: parent.right; margins: 12 }
                    spacing: 6
                    Icon { name: parent.parent.modelData.icon; color: Theme.muted; font.pixelSize: Theme.fsLead }
                    Text {
                        text: parent.parent.modelData.name
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        visible: parent.parent.modelData.temp > 0
                        text: Math.round(parent.parent.modelData.temp) + "°C"
                        color: parent.parent.modelData.temp > 85 ? Theme.attention : Theme.muted
                        font { family: Theme.fontNum; pixelSize: Theme.fsBody }
                    }
                }
                Text {
                    anchors { left: parent.left; top: parent.top; leftMargin: 12; topMargin: 32 }
                    text: root.pct(parent.modelData.usage)
                    color: Theme.text
                    font { family: Theme.fontNum; pixelSize: Theme.fsHeading; weight: Font.Medium }
                }
            }
        }
    }

    // Memory + storage
    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Repeater {
            model: [
                { name: "Memory", used: SystemStats.memUsed, total: SystemStats.memTotal, frac: SystemStats.mem },
                { name: "Storage", used: SystemStats.diskUsed, total: SystemStats.diskTotal, frac: SystemStats.disk }
            ]
            Rectangle {
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.preferredHeight: 66
                radius: 18
                color: Theme.surface

                ColumnLayout {
                    anchors { fill: parent; margins: 12 }
                    spacing: 6
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: parent.parent.parent.modelData.name
                            color: Theme.muted
                            font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: root.bytes(parent.parent.parent.modelData.used) + " / " + root.bytes(parent.parent.parent.modelData.total)
                            color: Theme.text
                            font { family: Theme.fontNum; pixelSize: Theme.fsBody }
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 6
                        radius: 3
                        color: Theme.track
                        Rectangle {
                            width: parent.width * parent.parent.parent.modelData.frac
                            height: parent.height
                            radius: 3
                            color: parent.parent.parent.modelData.frac > 0.9 ? Theme.attention : Theme.accent
                            Behavior on width { NumberAnimation { duration: 300 } }
                        }
                    }
                }
            }
        }
    }

    // Network + battery
    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredWidth: 2
            Layout.preferredHeight: 66
            radius: 18
            color: Theme.surface
            clip: true

            Sparkline {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 34
                maxValue: Math.max(256 * 1024, ...SystemStats.downHistory)
                values: SystemStats.downHistory
                color: Theme.text
                opacity: 0.6
            }
            RowLayout {
                anchors { top: parent.top; left: parent.left; right: parent.right; margins: 12 }
                spacing: 6
                Text { text: "Network"; color: Theme.muted; font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold } }
                Item { Layout.fillWidth: true }
                Icon { name: "arrow_downward"; color: Theme.muted; font.pixelSize: Theme.fsBody }
                Text { text: root.bytes(SystemStats.netDown) + "/s"; color: Theme.text; font { family: Theme.fontNum; pixelSize: Theme.fsBody } }
                Icon { name: "arrow_upward"; color: Theme.muted; font.pixelSize: Theme.fsBody }
                Text { text: root.bytes(SystemStats.netUp) + "/s"; color: Theme.text; font { family: Theme.fontNum; pixelSize: Theme.fsBody } }
            }
        }

        Rectangle {
            readonly property var dev: UPower.displayDevice
            readonly property real level: dev ? (dev.percentage <= 1 ? dev.percentage : dev.percentage / 100) : 0
            visible: dev && dev.isPresent
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.preferredHeight: 66
            radius: 18
            color: Theme.surface

            ColumnLayout {
                anchors { fill: parent; margins: 12 }
                spacing: 6
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "Battery"; color: Theme.muted; font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold } }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: root.pct(parent.parent.parent.level)
                        color: Theme.text
                        font { family: Theme.fontNum; pixelSize: Theme.fsBody }
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 6
                    radius: 3
                    color: Theme.track
                    Rectangle {
                        width: parent.width * parent.parent.parent.level
                        height: parent.height
                        radius: 3
                        color: parent.parent.parent.level < 0.2 && UPower.onBattery ? Theme.attention : Theme.accent
                    }
                }
            }
        }
    }
}
