pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The desktop's "enable animations" setting (GNOME interface schema, also set by GTK settings
// tools), followed live. Theme.reduceMotion combines it with the user's Appearance choice.
// Without gsettings it stays true: animations on.
Singleton {
    id: root

    property bool systemAnimations: true

    Process {
        running: true
        command: ["gsettings", "get", "org.gnome.desktop.interface", "enable-animations"]
        stdout: StdioCollector { onStreamFinished: root.systemAnimations = text.trim() !== "false" }
    }

    // Prints "enable-animations: true|false" on every change.
    Process {
        running: true
        command: ["gsettings", "monitor", "org.gnome.desktop.interface", "enable-animations"]
        stdout: SplitParser { onRead: line => root.systemAnimations = !line.includes("false") }
    }
}
