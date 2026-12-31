import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// Left edge drawer: search, pinned apps, all apps (grid or list) and a clipboard footer. Hover the
// left screen edge (or `qs ipc call popups toggle launcher`) to slide it out. Arrow keys move
// through Pinned and All apps; typing replaces both with fuzzy results. Enter launches, Esc closes.
PanelWindow {
    id: win

    readonly property real drawerWidth: 360
    readonly property real stripWidth: 4
    property bool hovered: false
    // Pinned (keybind / IPC / Arch logo) opens only on the screen under the cursor.
    readonly property bool pinned: Popups.pinned === "launcher" && Popups.pinnedScreen === (screen?.name ?? "")
    // Also stays open while its right-click menu is up (the pointer leaves the drawer for it).
    readonly property bool shown: hovered || pinned || appMenu.visible
    readonly property bool searching: field.text.trim() !== ""
    // "=2*(3+4)" evaluates a calculation; Enter copies the result.
    readonly property bool calcMode: Prefs.launcher.calculator && field.text.trim().startsWith("=")
    readonly property var calcResult: calcMode ? calc(field.text.trim().slice(1)) : null

    // File index for search: [{ isFile, name, path, comment }], rebuilt (async) each time the drawer opens.
    property var files: []

    // Clipboard footer: newest text clip from cliphist and the number of entries.
    property string clipNewest: ""
    property int clipCount: 0

    // Browse view keyboard selection: -1 = none, 0..pinned-1 = Pinned, then All apps.
    property int browseIndex: -1
    readonly property int pinnedCount: Apps.pinned.length
    readonly property bool gridView: Prefs.launcher.appView !== "list"
    readonly property int appCols: gridView ? 4 : 1

    // Desktop-entry ids with an open window, for the running dot in list view.
    readonly property var runningIds: {
        const ids = {}
        for (const t of ToplevelManager.toplevels.values) {
            const e = DesktopEntries.heuristicLookup(t.appId)
            if (e) ids[e.id] = true
        }
        return ids
    }

    anchors { top: true; bottom: true; left: true }
    margins { top: Theme.drawerInset - Theme.ear; bottom: Theme.drawerInset - Theme.ear }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    implicitWidth: drawerWidth
    // Closed: only a thin strip on the screen edge catches the pointer.
    mask: Region { item: shown ? panel : (Theme.edgeOn("left") ? strip : null) }
    WlrLayershell.namespace: "ledge-launcher"
    // OnDemand, not Exclusive: the focus grab below gives it the keyboard while pinned, and an
    // Exclusive layer ends that grab at once.
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // Pinned: a click outside closes it (Esc is handled by the search field).
    HyprlandFocusGrab {
        windows: [win, appMenu]
        active: win.pinned
        onCleared: win.close()
    }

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
            // Usage only decides between close matches (see Launches.maxBonus).
            .map(r => ({ e: r.e, s: r.s + Launches.bonus(r.e.id) }))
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
        else Launches.launch(entry)
        close()
    }

    function activate() {
        if (calcMode) { if (calcResult !== null) copyText(calcResult) }
        else if (searching) launch(list.model[list.currentIndex])
        else if (browseIndex >= 0) launch(browseEntry(browseIndex))
    }

    function browseEntry(i) {
        return i < pinnedCount ? Apps.pinned[i] : Apps.all[i - pinnedCount]
    }

    // Move the browse selection. Pinned is a 4-column grid; All apps has appCols columns.
    function browseMove(dir) {
        const P = pinnedCount, N = Apps.all.length, i = browseIndex
        if (P + N === 0) return
        if (i < 0) { if (dir === "down" || dir === "right") browseIndex = 0; return }
        let n = i
        if (dir === "left") n = Math.max(i - 1, 0)
        else if (dir === "right") n = Math.min(i + 1, P + N - 1)
        else if (dir === "down") {
            if (i < P) n = i + 4 < P ? i + 4 : P + (gridView ? i % 4 : 0)
            else n = i + appCols
            if (n >= P + N) n = i
        } else if (dir === "up") {
            if (i < P) n = i - 4 >= 0 ? i - 4 : -1
            else if (i - P - appCols >= 0) n = i - appCols
            else n = P > 0 ? Math.min(Math.floor((P - 1) / 4) * 4 + (gridView ? (i - P) % 4 : 0), P - 1) : -1
        }
        browseIndex = Math.min(n, P + N - 1)
        if (browseIndex >= P) allApps.currentView.positionViewAtIndex(browseIndex - P, ItemView.Contain)
        else if (browseIndex >= 0) allApps.currentView.positionViewAtBeginning()
    }

    // Wheel scrolling for All apps and search results. Flickable's own wheel handling moves only
    // a few pixels per notch, so the views turn it off (interactive: false) and wheelArea calls this.
    function wheelScroll(view, e) {
        const dy = e.pixelDelta.y !== 0 ? e.pixelDelta.y * 2 : e.angleDelta.y / 120 * 180
        const max = Math.max(view.contentHeight - view.height + view.originY, view.originY)
        view.contentY = Math.max(view.originY, Math.min(view.contentY - dy, max))
    }

    // Right-click menu for an app: open, its desktop actions, pin / unpin.
    function showMenu(item, x, y, entry) {
        if (!entry || entry.isFile) return
        const items = [{ text: "Open", icon: "open_in_new", action: () => launch(entry) }]
        for (const a of entry.actions ?? [])
            items.push({ text: a.name, icon: "subdirectory_arrow_right", action: () => { Launches.launch(entry, a); close() } })
        items.push({ separator: true })
        if (Apps.isPinned(entry.id)) items.push({ text: "Unpin", icon: "keep_off", action: () => Apps.unpin(entry.id) })
        else items.push({ text: "Pin", icon: "keep", action: () => Apps.pin(entry.id) })
        // Menu coordinates are screen coordinates: the drawer starts margins.top below the top.
        const p = item.mapToItem(null, x, y)
        appMenu.open(win.screen, p.x, p.y + win.margins.top, items)
    }

    ContextMenu {
        id: appMenu
        // Back in the drawer after the menu closes: keep it open unless the pointer is elsewhere.
        onDismissed: { win.hovered = true; menuGrace.restart() }
    }
    Timer { id: menuGrace; interval: 400; onTriggered: if (!panelHover.hovered) win.hovered = false }

    function openClipboard() {
        Quickshell.execDetached([Quickshell.shellPath("scripts/clipboard.sh")])
        close()
    }

    function close() {
        Popups.close()
        hovered = false
        field.text = ""
        browseIndex = -1
    }

    Connections {
        target: Popups
        function onQueryChanged() { if (win.shown && Popups.query !== "") field.text = Popups.query }
    }

    onShownChanged: {
        if (shown) {
            field.forceActiveFocus()
            appGrid.positionViewAtBeginning()
            appList.positionViewAtBeginning()
            if (Prefs.launcher.clipboard) clipReader.running = true; else clipCount = 0
        }
        else {
            field.text = ""; Popups.query = ""; browseIndex = -1
            reindexFiles()
        }
    }

    // The file index is rebuilt at startup and after each close, never on open: parsing ~10k
    // paths blocks the GUI thread for 20-40 ms, which dropped frames from the open animation.
    function reindexFiles() {
        if (Prefs.launcher.searchFiles) fileIndexer.running = true; else files = []
    }
    Component.onCompleted: reindexFiles()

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
                const lines = text.split("\n").filter(l => l.indexOf("\t") >= 0)
                let newest = ""
                for (const line of lines) {
                    const body = line.slice(line.indexOf("\t") + 1).trim()
                    if (body !== "" && !body.startsWith("[[ binary data")) { newest = body; break }
                }
                win.clipNewest = newest.replace(/\s+/g, " ")
                win.clipCount = lines.length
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
            id: panelHover
            onHoveredChanged: {
                if (hovered) { menuGrace.stop(); closeTimer.stop(); win.hovered = true }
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
                        onTextChanged: { list.currentIndex = 0; list.positionViewAtBeginning(); win.browseIndex = -1 }
                        Keys.onEscapePressed: win.close()
                        Keys.onReturnPressed: win.activate()
                        Keys.onEnterPressed: win.activate()
                        Keys.onDownPressed: {
                            if (win.searching) list.currentIndex = Math.min(list.currentIndex + 1, list.count - 1)
                            else win.browseMove("down")
                        }
                        Keys.onUpPressed: {
                            if (win.searching) list.currentIndex = Math.max(list.currentIndex - 1, 0)
                            else win.browseMove("up")
                        }
                        Keys.onLeftPressed: event => { if (win.searching) event.accepted = false; else win.browseMove("left") }
                        Keys.onRightPressed: event => { if (win.searching) event.accepted = false; else win.browseMove("right") }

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

            // Browse view: Pinned grid, All apps (grid or list, fills the rest and scrolls), clipboard footer
            ColumnLayout {
                visible: !win.searching
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 14

                ColumnLayout {
                    visible: win.pinnedCount > 0
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: "Pinned"
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 4
                        columnSpacing: 4
                        rowSpacing: 4

                        Repeater {
                            model: Apps.pinned
                            AppTile {
                                id: pinTile
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.preferredHeight: 72
                                entry: modelData
                                selected: win.browseIndex === index
                                onClicked: win.launch(modelData)
                                onMenuRequested: (x, y) => win.showMenu(pinTile, x, y, modelData)
                            }
                        }
                    }
                }

                // All apps
                Item {
                    id: allApps
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    readonly property var currentView: win.gridView ? appGrid : appList

                    RowLayout {
                        id: allHeader
                        anchors { top: parent.top; left: parent.left; right: parent.right }
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            text: "All apps"
                            color: Theme.muted
                            font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.DemiBold }
                        }

                        // Grid / list switch
                        Rectangle {
                            implicitWidth: viewRow.implicitWidth + 4
                            implicitHeight: 26
                            radius: 9
                            color: Theme.surface

                            Row {
                                id: viewRow
                                anchors.centerIn: parent
                                spacing: 2
                                Repeater {
                                    model: [{ view: "grid", icon: "grid_view" }, { view: "list", icon: "view_list" }]
                                    Rectangle {
                                        id: seg
                                        required property var modelData
                                        readonly property bool on: (modelData.view === "grid") === win.gridView
                                        width: 28
                                        height: 22
                                        radius: 7
                                        color: on ? Theme.surface3 : (segHover.hovered ? Theme.surface2 : "transparent")
                                        Icon {
                                            anchors.centerIn: parent
                                            name: seg.modelData.icon
                                            color: seg.on ? Theme.text : Theme.muted
                                            font.pixelSize: 15
                                        }
                                        HoverHandler { id: segHover; cursorShape: Qt.PointingHandCursor }
                                        TapHandler {
                                            onTapped: {
                                                Prefs.launcher.appView = seg.modelData.view
                                                if (win.browseIndex >= win.pinnedCount) win.browseIndex = win.pinnedCount
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    GridView {
                        id: appGrid
                        interactive: false
                        visible: win.gridView
                        anchors { top: allHeader.bottom; topMargin: 6; left: parent.left; right: parent.right; bottom: parent.bottom }
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        cellWidth: Math.floor(width / 4)
                        cellHeight: 76
                        model: win.gridView ? Apps.all : []
                        delegate: Item {
                            required property var modelData
                            required property int index
                            width: appGrid.cellWidth
                            height: appGrid.cellHeight
                            AppTile {
                                id: gridTile
                                anchors { fill: parent; margins: 2 }
                                entry: parent.modelData
                                selected: win.browseIndex === win.pinnedCount + parent.index
                                onClicked: win.launch(parent.modelData)
                                onMenuRequested: (x, y) => win.showMenu(gridTile, x, y, parent.modelData)
                            }
                        }
                    }

                    ListView {
                        id: appList
                        interactive: false
                        visible: !win.gridView
                        anchors { top: allHeader.bottom; topMargin: 6; left: parent.left; right: parent.right; bottom: parent.bottom }
                        clip: true
                        spacing: 1
                        boundsBehavior: Flickable.StopAtBounds
                        model: win.gridView ? [] : Apps.all
                        delegate: Rectangle {
                            id: appRow
                            required property var modelData
                            required property int index
                            readonly property bool selected: win.browseIndex === win.pinnedCount + index
                            // The first app of each letter shows that letter in the gutter.
                            readonly property string letter: {
                                const l = (modelData.name || "?")[0].toUpperCase()
                                const prev = index > 0 ? (Apps.all[index - 1]?.name || "")[0]?.toUpperCase() : ""
                                return l === prev ? "" : l
                            }
                            width: ListView.view.width
                            height: 44
                            radius: 10
                            color: selected ? Theme.surface : (rowHover.hovered ? Qt.rgba(1, 1, 1, 0.04) : "transparent")

                            RowLayout {
                                anchors { fill: parent; rightMargin: 10 }
                                spacing: 10
                                Text {
                                    Layout.preferredWidth: 18
                                    horizontalAlignment: Text.AlignHCenter
                                    text: appRow.letter
                                    color: Theme.accent
                                    font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.DemiBold }
                                }
                                IconImage {
                                    implicitSize: 28
                                    source: Quickshell.iconPath(appRow.modelData.icon, "application-x-executable")
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text {
                                        Layout.fillWidth: true
                                        text: appRow.modelData.name
                                        color: Theme.text
                                        elide: Text.ElideRight
                                        font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.Medium }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        visible: text !== ""
                                        text: appRow.modelData.genericName || appRow.modelData.comment || ""
                                        color: Theme.muted
                                        elide: Text.ElideRight
                                        font { family: Theme.font; pixelSize: Theme.fsCaption }
                                    }
                                }
                                Rectangle {
                                    visible: win.runningIds[appRow.modelData.id] === true
                                    implicitWidth: 6
                                    implicitHeight: 6
                                    radius: 3
                                    color: Theme.accent
                                }
                            }
                            HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: win.launch(appRow.modelData) }
                            TapHandler {
                                acceptedButtons: Qt.RightButton
                                onTapped: (p) => win.showMenu(appRow, p.position.x, p.position.y, appRow.modelData)
                            }
                        }
                    }
                }

                // Clipboard footer: newest clip and the count; opens the clipboard picker.
                Rectangle {
                    visible: Prefs.launcher.clipboard && win.clipCount > 0
                    Layout.fillWidth: true
                    implicitHeight: 36
                    radius: 10
                    color: clipHover.hovered ? Theme.surface2 : Theme.surface

                    RowLayout {
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                        spacing: 10
                        Icon { name: "content_paste"; color: Theme.muted; font.pixelSize: 16 }
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            textFormat: Text.PlainText
                            text: win.clipNewest
                            color: Theme.textSoft
                            font { family: Theme.fontMono; pixelSize: Theme.fsBody }
                        }
                        Text {
                            text: "Clipboard · " + win.clipCount
                            color: Theme.muted
                            font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.Medium }
                        }
                    }
                    HoverHandler { id: clipHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: win.openClipboard() }
                }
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
                interactive: false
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
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: (p) => win.showMenu(row, p.position.x, p.position.y, row.modelData)
                    }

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

        // Wheel only (no buttons, no hover), so taps and hover still reach the tiles underneath.
        MouseArea {
            id: wheelArea
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            cursorShape: undefined   // MouseArea sets an arrow cursor by default; unset it so the items below keep theirs
            onWheel: wheel => {
                const view = win.searching ? (win.calcMode ? null : list) : allApps.currentView
                const p = view ? view.mapFromItem(wheelArea, wheel.x, wheel.y) : null
                if (!p || p.x < 0 || p.y < 0 || p.x > view.width || p.y > view.height) { wheel.accepted = false; return }
                win.wheelScroll(view, wheel)
            }
        }
    }
}
