pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Night light = a long-running hyprsunset; stopping the process restores colours.
// The on/off state is saved to ~/.config/ledge/nightlight.json so a reload or a new
// session keeps it.
Singleton {
    id: root
    property bool on: false
    readonly property int temperature: 4500
    readonly property string stateDir: Quickshell.env("HOME") + "/.config/ledge"

    function toggle(): void {
        on = !on
        Quickshell.execDetached(["mkdir", "-p", stateDir])
        stateFile.setText(JSON.stringify({ on }) + "\n")
    }

    FileView {
        id: stateFile
        printErrors: false
        path: root.stateDir + "/nightlight.json"
        blockLoading: true
        watchChanges: false
    }

    Component.onCompleted: {
        try { on = JSON.parse(stateFile.text()).on === true } catch (e) {}
    }

    Process {
        running: root.on
        command: ["hyprsunset", "-t", String(root.temperature)]
    }
}
