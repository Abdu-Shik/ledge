import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// Left edge drawer: search, pinned apps, clipboard history. Hover the left screen edge (or
// `qs ipc call popups toggle launcher`) to slide it out. Typing replaces the browse view with
// fuzzy results: Up/Down to pick, Enter to launch, Esc to close.
PanelWindow {
    id: win

    readonly property real drawerWidth: 360
    readonly property real stripWidth: 4
    property bool hovered: false
    readonly property bool pinned: Popups.pinned === "launcher"
    readonly property bool shown: hovered || pinned
    readonly property bool searching: field.text.trim() !== ""
    // "=2*(3+4)" evaluates a calculation; Enter copies the result.
    readonly property bool calcMode: Prefs.launcher.calculator && field.text.trim().startsWith("=")
    readonly property var calcResult: calcMode ? calc(field.text.trim().slice(1)) : null

    // File index for search: [{ isFile, name, path, comment }], rebuilt (async) each time the drawer opens.
    property var files: []

    // Recent text clips from cliphist: [{ id, text }]
    property var clips: []

    anchors { top: true; bottom: true; left: true }
    margins { top: Theme.drawerInset - Theme.ear; bottom: Theme.drawerInset - Theme.ear }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    implicitWidth: drawerWidth
    // Closed: only a thin strip on the screen edge catches the pointer.
    mask: Region { item: shown ? panel : (Theme.edgeOn("left") ? strip : null) }
    WlrLayershell.namespace: "ledge-launcher"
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
        if (q === "") return []
        // Settings › Launcher and edges › Launcher search picks the sources.
        const apps = !Prefs.launcher.searchApps ? [] : DesktopEntries.applications.values
            .filter(e => !e.noDisplay)
            .map(e => ({ e, s: Math.max(score(q, e.name), score(q, e.genericName || "") - 2, score(q, e.id || "") - 4) }))
            .filter(r => r.s >= 0)
            .sort((a, b) => b.s - a.s)
            .map(r => r.e)
        // Apps first, then up to 6 matching files (queries of 2+ characters only).
        if (q.length < 2 || !Prefs.launcher.searchFiles) return apps
        const found = files
            .map(f => ({ f, s: score(q, f.name) }))
            .filter(r => r.s >= 0)
            .sort((a, b) => b.s - a.s)
            .slice(0, 6)
            .map(r => r.f)
        return apps.concat(found)
    }

    // Arithmetic only (+ - * / % ^ and parens); anything else gives null.
    function calc(expr) {
        const src = expr.replace(/,/g, ".").replace(/\s+/g, "")
        if (src === "" || !/^[0-9+\-*\/%^().]+$/.test(src)) return null
        let i = 0
        const fail = () => { throw new Error("syntax") }
        function number() {
            const m = /^[0-9]*\.?[0-9]+|^[0-9]+\./.exec(src.slice(i))
            if (!m) fail()
            i += m[0].length
            return parseFloat(m[0])
        }
        function atom() {
            if (src[i] === "(") {
                i++
                const v = sum()
                if (src[i++] !== ")") fail()
                return v
            }
            if (src[i] === "-") { i++; return -atom() }
            if (src[i] === "+") { i++; return atom() }
            return number()
        }
        function power() {
            const base = atom()
            if (src[i] === "^") { i++; return Math.pow(base, power()) }
            return base
        }
        function product() {
            let v = power()
            while (src[i] === "*" || src[i] === "/" || src[i] === "%") {
                const op = src[i++]
                const r = power()
                v = op === "*" ? v * r : (op === "/" ? v / r : v % r)
            }
            return v
        }
        function sum() {
            let v = product()
            while (src[i] === "+" || src[i] === "-") {
                const op = src[i++]
                const r = product()
                v = op === "+" ? v + r : v - r
            }
            return v
        }
        try {
            const v = sum()
            if (i !== src.length || !isFinite(v)) return null
            return String(Math.round(v * 1e10) / 1e10)
        } catch (err) { return null }
    }

    function copyText(t) {
        Quickshell.execDetached(["wl-copy", t])
        close()
    }

    function launch(entry) {
        if (!entry) return
        if (entry.isFile) Quickshell.execDetached(["xdg-open", entry.path])
        else entry.execute()
        close()
    }

    function copyClip(id) {
        Quickshell.execDetached(["sh", "-c", "cliphist decode \"$1\" | wl-copy", "_", id])
        close()
    }

    function activate() {
        if (calcMode) { if (calcResult !== null) copyText(calcResult) }
        else if (searching) launch(list.model[list.currentIndex])
    }

    function close() {
        Popups.close()
        hovered = false
        field.text = ""
    }

    Connections {
        target: Popups
        function onQueryChanged() { if (win.shown && Popups.query !== "") field.text = Popups.query }
    }

    onShownChanged: {
        if (shown) {
            field.forceActiveFocus()
            if (Prefs.launcher.clipboard) clipReader.running = true; else clips = []
            if (Prefs.launcher.searchFiles) fileIndexer.running = true; else files = []
        }
        else { field.text = ""; Popups.query = "" }
    }

    // Files under $HOME (hidden files and gitignored paths skipped), 6 levels deep.
    Process {
        id: fileIndexer
        command: ["rg", "--files", "--max-depth", "6", "-g", "!node_modules", "-g", "!__pycache__", Quickshell.env("HOME")]
        stdout: StdioCollector {
            onStreamFinished: {
                const home = Quickshell.env("HOME") + "/"
                win.files = text.split("\n").filter(p => p !== "").map(p => {
                    const i = p.lastIndexOf("/")
                    return { isFile: true, path: p, name: p.slice(i + 1), comment: p.slice(0, i).replace(home, "~/") }
                })
            }
        }
    }

    Process {
        id: clipReader
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = []
                for (const line of text.split("\n")) {
                    const tab = line.indexOf("\t")
                    if (tab < 0) continue
                    const body = line.slice(tab + 1).trim()
                    if (body === "" || body.startsWith("[[ binary data")) continue
                    out.push({ id: line.slice(0, tab), text: body })
                    if (out.length >= 4) break
                }
                win.clips = out
            }
        }
    }

    Item {
        id: strip
        width: win.stripWidth
        y: Theme.ear
        height: parent.height - 2 * Theme.ear
        // Open only after the pointer has rested on the edge, so a passing cursor does not trigger it.
        HoverHandler {
            enabled: Theme.edgeOn("left")
            onHoveredChanged: {
                if (hovered) dwell.restart()
                else dwell.stop()
            }
        }
        Timer { id: dwell; interval: Theme.edgeDwell; onTriggered: { closeTimer.stop(); win.hovered = true } }
    }

    Item {
        id: panel
        height: parent.height
        width: win.drawerWidth
        x: win.shown ? 0 : -width
        visible: x > -width + 1
        Behavior on x { NumberAnimation { duration: Theme.ms(220); easing.type: Easing.OutCubic } }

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
            spacing: 14

            // Search
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 44
                radius: 12
                color: Theme.surface

                RowLayout {
                    anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                    spacing: 10
                    Icon { name: "search"; color: Theme.muted }
                    TextInput {
                        id: field
                        Layout.fillWidth: true
                        color: Theme.text
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.bg
                        clip: true
                        font { family: Theme.font; pixelSize: Theme.fsLead; weight: Font.Medium }
                        onTextChanged: { list.currentIndex = 0; list.positionViewAtBeginning() }
                        Keys.onEscapePressed: win.close()
                        Keys.onReturnPressed: win.activate()
                        Keys.onEnterPressed: win.activate()
                        Keys.onDownPressed: list.currentIndex = Math.min(list.currentIndex + 1, list.count - 1)
                        Keys.onUpPressed: list.currentIndex = Math.max(list.currentIndex - 1, 0)

                        Text {
                            visible: field.text === ""
                            text: {
                                const s = [Prefs.launcher.searchApps ? "apps" : "", Prefs.launcher.searchFiles ? "files" : ""].filter(x => x)
                                const what = s.length ? "Search " + s.join(" and ") : "Search"
                                return Prefs.launcher.calculator ? what + ", or = to calculate" : what
                            }
                            color: Theme.muted
                            font: field.font
                        }
                    }
                }
            }

            // Browse view: pinned apps + clipboard
            ColumnLayout {
                visible: !win.searching
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 14

                Text {
                    text: "Pinned"
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 4
                    columnSpacing: 10
                    rowSpacing: 10

                    Repeater {
                        model: Apps.pinned

                        Item {
                            id: tile
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 74

                            Rectangle {
                                anchors.fill: parent
                                radius: 12
                                color: tileHover.hovered ? Theme.surface : "transparent"
                            }
                            ColumnLayout {
                                anchors { fill: parent; topMargin: 8; bottomMargin: 6; leftMargin: 2; rightMargin: 2 }
                                spacing: 6
                                Rectangle {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.preferredWidth: 44
                                    Layout.preferredHeight: 44
                                    radius: 12
                                    color: Theme.surface2
                                    IconImage {
                                        anchors.centerIn: parent
                                        implicitSize: 28
                                        source: Quickshell.iconPath(tile.modelData.icon, "application-x-executable")
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: tile.modelData.name
                                    color: Theme.text
                                    font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.Medium }
                                }
                            }
                            HoverHandler { id: tileHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: win.launch(tile.modelData) }
                        }
                    }
                }

                Text {
                    visible: win.clips.length > 0
                    text: "Clipboard"
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                }

                ColumnLayout {
                    visible: win.clips.length > 0
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: win.clips

                        Rectangle {
                            id: clip
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 38
                            radius: 10
                            color: clipHover.hovered ? Theme.surface2 : Theme.surface

                            Text {
                                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                textFormat: Text.PlainText
                                text: clip.modelData.text.replace(/\s+/g, " ")
                                color: Theme.textSoft
                                font { family: Theme.fontMono; pixelSize: Theme.fsBody }
                            }
                            HoverHandler { id: clipHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: win.copyClip(clip.modelData.id) }
                        }
                    }
                }

                Item { Layout.fillHeight: true }
            }

            // Calculator result
            Rectangle {
                visible: win.calcMode
                Layout.fillWidth: true
                implicitHeight: 72
                radius: 12
                color: Theme.surface
                ColumnLayout {
                    anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                    spacing: 2
                    Item { Layout.fillHeight: true }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: win.calcResult !== null ? "= " + win.calcResult : "Type a calculation"
                        color: win.calcResult !== null ? Theme.accent : Theme.muted
                        font { family: Theme.fontNum; pixelSize: Theme.fsHeading; weight: Font.DemiBold }
                    }
                    Text {
                        visible: win.calcResult !== null
                        text: "Enter to copy"
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsCaption }
                    }
                    Item { Layout.fillHeight: true }
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: if (win.calcResult !== null) win.copyText(win.calcResult) }
            }

            // Search results
            ListView {
                id: list
                visible: win.searching && !win.calcMode
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: win.searching ? win.search(field.text) : []
                currentIndex: 0
                highlightMoveDuration: 80

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool current: ListView.isCurrentItem
                    width: ListView.view.width
                    height: 46
                    radius: 12
                    color: current ? Theme.surface : (hover.hovered ? Qt.rgba(1, 1, 1, 0.04) : "transparent")

                    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: win.launch(row.modelData) }

                    RowLayout {
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                        spacing: 12
                        IconImage {
                            visible: row.modelData.isFile !== true
                            implicitSize: 28
                            source: row.modelData.isFile ? "" : Quickshell.iconPath(row.modelData.icon, "application-x-executable")
                        }
                        Icon {
                            visible: row.modelData.isFile === true
                            name: "description"
                            color: Theme.muted
                            font.pixelSize: Theme.fsHeading
                            Layout.preferredWidth: 28
                            horizontalAlignment: Text.AlignHCenter
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                Layout.fillWidth: true
                                text: row.modelData.name
                                color: Theme.text
                                elide: Text.ElideRight
                                font { family: Theme.font; pixelSize: Theme.fsLead; weight: Font.Medium }
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: text !== ""
                                text: row.modelData.isFile ? row.modelData.comment : (row.modelData.genericName || row.modelData.comment || "")
                                color: Theme.muted
                                elide: Text.ElideRight
                                font { family: Theme.font; pixelSize: Theme.fsCaption }
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: list.count === 0
                    text: "Nothing matches"
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fsLabel }
                }
            }
        }
    }
}
