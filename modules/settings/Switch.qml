import QtQuick
import qs.config

// On/off switch for a SettingRow. `locked` shows it on and dimmed and ignores taps.
Rectangle {
    id: sw

    property bool on: false
    property bool locked: false
    signal toggled()

    readonly property bool shownOn: on || locked

    implicitWidth: 40
    implicitHeight: 22
    radius: 11
    color: shownOn ? Theme.accent : Theme.dim
    opacity: locked ? 0.6 : 1
    Behavior on color { ColorAnimation { duration: Theme.ms(120) } }

    Rectangle {
        y: 2
        x: sw.shownOn ? sw.width - width - 2 : 2
        width: 18
        height: 18
        radius: 9
        color: sw.shownOn ? Theme.accentInk : Theme.textSoft
        Behavior on x { NumberAnimation { duration: Theme.ms(120) } }
    }

    HoverHandler { cursorShape: sw.locked ? Qt.ArrowCursor : Qt.PointingHandCursor }
    TapHandler { enabled: !sw.locked; onTapped: sw.toggled() }
}
