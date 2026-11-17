//@ pragma UseQApplication
import Quickshell
import Quickshell.Io
import QtQuick
import "bar"

ShellRoot {
    // One set of notches per screen; screens appear/disappear on hotplug.
    Variants {
        model: Quickshell.screens

        Bar {
            required property var modelData
            screen: modelData
        }
    }

    // qs ipc call popups toggle <workspaces|island|status>
    IpcHandler {
        target: "popups"
        function toggle(name: string): void { Popups.toggle(name) }
        function close(): void { Popups.close() }
    }
}
