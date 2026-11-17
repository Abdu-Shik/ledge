pragma Singleton
import Quickshell
import QtQuick

// Shared popup state. `pinned` forces a popup open (IPC / keybind); empty = none.
Singleton {
    property string pinned: ""

    function toggle(name) { pinned = (pinned === name) ? "" : name }
    function close() { pinned = "" }
}
