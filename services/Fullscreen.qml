pragma Singleton
import Quickshell
import Quickshell.Hyprland
import QtQuick

// True while the focused workspace has a fullscreen window. Edge strips ignore the pointer then,
// so they cannot steal clicks from a fullscreen app (games, video).
Singleton {
    id: root

    readonly property bool active: Hyprland.focusedWorkspace?.lastIpcObject?.hasfullscreen ?? false

    // Workspace state is only refreshed on demand, so do it when something relevant changes.
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            switch (event.name) {
            case "fullscreen":
            case "workspace":
            case "workspacev2":
            case "focusedmon":
            case "focusedmonv2":
            case "activewindow":
            case "movewindow":
            case "closewindow":
                Hyprland.refreshWorkspaces()
            }
        }
    }
}
