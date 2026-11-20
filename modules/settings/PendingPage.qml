import QtQuick
import QtQuick.Layouts
import qs.config

// Placeholder for a Settings section that is not built yet: its heading and a note.
SettingsPage {
    Text {
        Layout.fillWidth: true
        Layout.topMargin: 8
        wrapMode: Text.Wrap
        text: "Not built yet."
        color: Theme.muted
        font { family: Theme.font; pixelSize: Theme.fsLabel }
    }
}
