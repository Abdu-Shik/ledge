pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Night light = a long-running hyprsunset; stopping the process restores colours.
Singleton {
    id: root
    property bool on: false
    readonly property int temperature: 4500

    function toggle(): void { on = !on }

    Process {
        running: root.on
        command: ["hyprsunset", "-t", String(root.temperature)]
    }
}
