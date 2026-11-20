import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.services

// Card on top of the island popup while recording: what is recorded, the file and its size, Stop.
Rectangle {
    id: root
    implicitHeight: 64
    radius: 16
    color: Theme.surface

    property real fileSize: 0     // bytes
    function size(n) {
        if (n <= 0) return ""
        const mb = n / 1048576
        return mb >= 1024 ? (mb / 1024).toFixed(1) + " GB" : mb.toFixed(1) + " MB"
    }

    Timer {
        interval: 2000; repeat: true; triggeredOnStart: true
        running: root.visible && Capture.recording
        onTriggered: { if (!sizer.running) { sizer.command = ["stat", "-c", "%s", Capture.recordFile]; sizer.running = true } }
    }
    Process {
        id: sizer
        stdout: StdioCollector { onStreamFinished: root.fileSize = Number(text) || 0 }
    }

    RowLayout {
        anchors { fill: parent; leftMargin: 14; rightMargin: 12 }
        spacing: 12

        Rectangle {
            Layout.preferredWidth: 40; Layout.preferredHeight: 40; radius: 12
            color: Theme.recSurface
            Rectangle { anchors.centerIn: parent; width: 14; height: 14; radius: 7; color: Theme.rec }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                textFormat: Text.StyledText
                text: "Recording " + Capture.recordTarget + (Capture.recordSound !== "none"
                    ? " <font color='" + Theme.muted + "'>· with " + (Capture.recordSound === "mic" ? "the mic" : "system sound") + "</font>" : "")
                color: Theme.text
                font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
            }
            Text {
                Layout.fillWidth: true
                elide: Text.ElideMiddle
                text: Capture.recordFile.replace(Quickshell.env("HOME"), "~") + (root.fileSize > 0 ? " · " + root.size(root.fileSize) : "")
                color: Theme.muted
                font { family: Theme.font; pixelSize: Theme.fsBody }
            }
        }
        Rectangle {
            Layout.preferredHeight: 30
            Layout.preferredWidth: stopRow.implicitWidth + 28
            radius: 15
            color: stopHover.hovered ? "#4a2020" : Theme.recButton
            Row {
                id: stopRow
                anchors.centerIn: parent
                spacing: 8
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; radius: 2; color: Theme.recText }
                Text { text: "Stop"; color: Theme.recText; font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold } }
            }
            HoverHandler { id: stopHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: Capture.stopRecording() }
        }
    }
}
