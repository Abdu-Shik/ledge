pragma Singleton
import Quickshell
import QtQuick

// Shared popup state. `pinned` forces a popup open (IPC / keybind); empty = none.
Singleton {
    property string pinned: ""
    // Height of the right-corner notch; toasts stack below it instead of covering its popup.
    property real rightExtent: 0
    // Number of notification drawers currently open; toasts hide while this is above zero.
    property int notifDrawers: 0
    // Connection list expanded in the status popup: "", "wifi" or "bluetooth".
    property string detail: ""

    function toggle(name) { pinned = (pinned === name) ? "" : name }
    function close() { pinned = ""; detail = "" }
}
