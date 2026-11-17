import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts

// Left edge drawer: app launcher. Hover the left screen edge (or `qs ipc call popups toggle launcher`)
// to slide it out; type to fuzzy-search, Up/Down to pick, Enter to launch, Esc to close.
PanelWindow {
    id: win

    readonly property real drawerWidth: 360
    readonly property real stripWidth: 4
    property bool hovered: false
    readonly property bool pinned: Popups.pinned === "launcher"
    readonly property bool shown: hovered || pinned

    anchors { top: true; bottom: true; left: true }
    margins { top: Theme.drawerInset - Theme.ear; bottom: Theme.drawerInset - Theme.ear }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    implicitWidth: drawerWidth
    // Closed: only a thin strip on the screen edge catches the pointer.
    mask: Region { item: shown ? panel : strip }
    WlrLayershell.namespace: "myde-launcher"
    WlrLayershell.keyboardFocus: pinned ? WlrKeyboardFocus.Exclusive
        : (shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None)

    // Rank entries against the query: subsequence match, bonus for prefix / word start / runs.
    function score(query, text) {
        const t = text.toLowerCase()
        let ti = 0, s = 0, run = 0
        for (let qi = 0; qi < query.length; qi++) {
            const idx = t.indexOf(query[qi], ti)
            if (idx < 0) return -1
            run = (idx === ti && qi > 0) ? run + 1 : 0
            s += 1 + run * 2
            if (idx === 0) s += 8
            else if (" -_.".indexOf(t[idx - 1]) >= 0) s += 4
            ti = idx + 1
        }
        const sub = t.indexOf(query)
        if (sub >= 0) s += 10 + (sub === 0 ? 10 : 0)
        return s - t.length * 0.05
    }

    function search(text) {
        const q = text.trim().toLowerCase()
        const apps = DesktopEntries.applications.values.filter(e => !e.noDisplay)
        if (q === "")
            return apps.sort((a, b) => a.name.localeCompare(b.name))
        return apps
            .map(e => ({ e, s: Math.max(score(q, e.name), score(q, e.genericName || "") - 2, score(q, e.id || "") - 4) }))
            .filter(r => r.s >= 0)
            .sort((a, b) => b.s - a.s)
            .map(r => r.e)
    }

    function launch(entry) {
        if (!entry) return
        entry.execute()
        close()
    }

    function close() {
        Popups.close()
        hovered = false
        field.text = ""
    }

    onShownChanged: {
        if (shown) field.forceActiveFocus()
        else field.text = ""
    }

    Item {
        id: strip
        width: win.stripWidth
        y: Theme.ear
        height: parent.height - 2 * Theme.ear
        HoverHandler { onHoveredChanged: if (hovered) { closeTimer.stop(); win.hovered = true } }
    }

    Item {
        id: panel
        height: parent.height
        width: win.drawerWidth
        x: win.shown ? 0 : -width
        visible: x > -width + 1
        Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        HoverHandler {
            onHoveredChanged: {
                if (hovered) { closeTimer.stop(); win.hovered = true }
                else closeTimer.restart()
            }
        }
        Timer { id: closeTimer; interval: 0; onTriggered: win.hovered = false }

        Rectangle {
            id: body
            anchors { fill: parent; topMargin: Theme.ear; bottomMargin: Theme.ear }
            color: Theme.bg
            topRightRadius: Theme.drawerRadius
            bottomRightRadius: Theme.drawerRadius
        }
        // Concave fillets where the drawer meets the screen edge.
        Ear { corner: "bottomLeft"; anchors { left: body.left; bottom: body.top } }
        Ear { corner: "topLeft"; anchors { left: body.left; top: body.bottom } }

        ColumnLayout {
            anchors { fill: parent; margins: 18; topMargin: 18 + Theme.ear; bottomMargin: 18 + Theme.ear }
            spacing: 12

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 40
                radius: 14
                color: Theme.surface

                RowLayout {
                    anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                    spacing: 8
                    Icon { name: "search"; color: Theme.muted }
                    TextInput {
                        id: field
                        Layout.fillWidth: true
                        color: Theme.text
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.bg
                        clip: true
                        font { family: Theme.font; pixelSize: 14 }
                        onTextChanged: { list.currentIndex = 0; list.positionViewAtBeginning() }
                        Keys.onEscapePressed: win.close()
                        Keys.onReturnPressed: win.launch(list.model[list.currentIndex])
                        Keys.onEnterPressed: win.launch(list.model[list.currentIndex])
                        Keys.onDownPressed: list.currentIndex = Math.min(list.currentIndex + 1, list.count - 1)
                        Keys.onUpPressed: list.currentIndex = Math.max(list.currentIndex - 1, 0)

                        Text {
                            visible: field.text === ""
                            text: "Search apps"
                            color: Theme.muted
                            font: field.font
                        }
                    }
                }
            }

            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: win.shown ? win.search(field.text) : []
                currentIndex: 0
                highlightMoveDuration: 80

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool current: ListView.isCurrentItem
                    width: ListView.view.width
                    height: 46
                    radius: 14
                    color: current ? Theme.surface : (hover.hovered ? Qt.rgba(1, 1, 1, 0.04) : "transparent")

                    HoverHandler { id: hover }
                    TapHandler { onTapped: win.launch(row.modelData) }

                    RowLayout {
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                        spacing: 12
                        IconImage {
                            implicitSize: 28
                            source: Quickshell.iconPath(row.modelData.icon, "application-x-executable")
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                Layout.fillWidth: true
                                text: row.modelData.name
                                color: Theme.text
                                elide: Text.ElideRight
                                font { family: Theme.font; pixelSize: 14; weight: Font.Medium }
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: text !== ""
                                text: row.modelData.genericName || row.modelData.comment || ""
                                color: Theme.muted
                                elide: Text.ElideRight
                                font { family: Theme.font; pixelSize: 11 }
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: list.count === 0
                    text: "No apps match"
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: 13 }
                }
            }
        }
    }
}
