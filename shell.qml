//@ pragma UseQApplication
import Quickshell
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
}
