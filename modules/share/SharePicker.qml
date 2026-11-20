import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// Screen-share picker. xdg-desktop-portal-hyprland runs dist/ledge-share-picker, which asks us
// (qs ipc call share pick <dir>) to show this dialog and waits on <dir>/out for the answer in
// the same format as hyprland-share-picker: "[SELECTION]<flags>/<screen|window|region>:<data>".
PanelWindow {
    id: win

    readonly property string dir: Share.pickerDir
    readonly property bool shown: dir !== ""

    // Entire screen / Window / Region
    property string tab: "screens"
    property string screenName: ""
    property string windowId: ""
    property string region: ""         // "NAME@x,y,w,h", empty until picked
    property string regionLabel: ""
    property bool remember: false
    property bool selecting: false      // slurp is running: hide the dialog
    property var windows: []

    readonly property string selection: {
        if (tab === "screens" && screenName !== "") return "screen:" + screenName
        if (tab === "windows" && windowId !== "") return "window:" + windowId
        if (tab === "region" && region !== "") return "region:" + region
        return ""
    }

    // Show on the focused monitor.
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: shown && !selecting ? Qt.rgba(0, 0, 0, 0.55) : "transparent"
    visible: shown
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "ledge-share-picker"
    WlrLayershell.keyboardFocus: shown && !selecting ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: Region { item: selecting ? null : dialog }

    // "<id>[HC>]<class>[HT>]<title>[HE>]<address>[HA>]" entries, written by the helper script.
    function parseWindows(raw) {
        const out = []
        for (const part of raw.split("[HA>]")) {
            const c = part.indexOf("[HC>]"), t = part.indexOf("[HT>]"), e = part.indexOf("[HE>]")
            if (c < 0 || t < 0 || e < 0) continue
            out.push({ id: part.slice(0, c).trim(), cls: part.slice(c + 5, t), title: part.slice(t + 5, e) })
        }
        return out
    }

    function finish(answer) {
        writer.command = ["sh", "-c", "printf '%s\\n' \"$1\" > \"$2\"", "_", answer, win.dir + "/out"]
        writer.running = true
        Share.pickerDir = ""
    }
    function confirm() {
        if (selection === "") return
        finish("[SELECTION]" + (remember ? "r" : "") + "/" + selection)
    }
    function cancel() { finish("") }
    Connections { target: Share; function onConfirmRequested() { win.confirm() } function onCancelRequested() { win.cancel() } }

    onShownChanged: {
        if (!shown) return
        tab = "screens"
        windowId = ""
        region = ""
        regionLabel = ""
        remember = false
        screenName = win.screen?.name ?? ""
        listReader.running = true
    }

    Process { id: writer }

    Process {
        id: listReader
        command: ["cat", win.dir + "/windows"]
        stdout: StdioCollector {
            onStreamFinished: {
                win.windows = win.parseWindows(text)
                if (win.windows.length > 0) win.windowId = win.windows[0].id
            }
        }
    }

    Process {
        id: slurp
        command: ["slurp", "-f", "%o@%x,%y,%w,%h"]
        stdout: StdioCollector {
            onStreamFinished: {
                win.selecting = false
                const m = text.trim().match(/^(.+)@(-?\d+),(-?\d+),(\d+),(\d+)$/)
                if (!m) return
                // slurp reports global coordinates; the portal wants them relative to the output.
                const s = Quickshell.screens.find(s => s.name === m[1])
                const x = parseInt(m[2]) - (s?.x ?? 0), y = parseInt(m[3]) - (s?.y ?? 0)
                win.region = m[1] + "@" + x + "," + y + "," + m[4] + "," + m[5]
                win.regionLabel = m[4] + " × " + m[5] + " on " + m[1]
            }
        }
    }

    // Click outside the dialog cancels.
    MouseArea { anchors.fill: parent; onClicked: win.cancel() }

    FocusScope {
        anchors.fill: parent
        focus: win.shown
        Keys.onEscapePressed: win.cancel()
        Keys.onReturnPressed: win.confirm()
        Keys.onEnterPressed: win.confirm()

        Rectangle {
            id: dialog
            anchors.centerIn: parent
            width: 720
            height: body.implicitHeight + 48
            radius: Theme.drawerRadius
            color: Theme.bg
            visible: !win.selecting

            MouseArea { anchors.fill: parent }   // swallow clicks so they do not cancel

            ColumnLayout {
                id: body
                anchors { fill: parent; margins: 24 }
                spacing: 16

                RowLayout {
                    spacing: 14
                    Rectangle {
                        Layout.preferredWidth: 44
                        Layout.preferredHeight: 44
                        radius: 12
                        color: Theme.attentionSurface
                        Icon { anchors.centerIn: parent; name: "present_to_all"; color: Theme.attention; font.pixelSize: Theme.fsHeading }
                    }
                    ColumnLayout {
                        spacing: 2
                        Text {
                            text: "Share your screen"
                            color: Theme.text
                            font { family: Theme.fontNum; pixelSize: Theme.fsTitle + 2; weight: Font.DemiBold }
                        }
                        Text {
                            text: "Pick what others will see. You can stop anytime from the bar."
                            color: Theme.muted
                            font { family: Theme.font; pixelSize: Theme.fsLabel }
                        }
                    }
                }

                // Source type
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        model: [{ id: "screens", label: "Entire screen" }, { id: "windows", label: "Window" }, { id: "region", label: "Region" }]
                        Rectangle {
                            required property var modelData
                            readonly property bool on: win.tab === modelData.id
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 38
                            radius: 10
                            color: on ? Theme.track : (tabHover.hovered ? Theme.surface2 : Theme.surface)
                            Text {
                                anchors.centerIn: parent
                                text: parent.modelData.label
                                color: parent.on ? Theme.text : Theme.muted
                                font { family: Theme.font; pixelSize: Theme.fsLabel; weight: parent.on ? Font.DemiBold : Font.Medium }
                            }
                            HoverHandler { id: tabHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: win.tab = parent.modelData.id }
                        }
                    }
                }

                // Screens
                RowLayout {
                    visible: win.tab === "screens"
                    Layout.fillWidth: true
                    spacing: 12
                    Repeater {
                        model: Quickshell.screens
                        Rectangle {
                            id: card
                            required property var modelData
                            readonly property bool on: win.screenName === modelData.name
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 190
                            radius: 14
                            color: Theme.surface
                            border { width: 2; color: on ? Theme.accent : "transparent" }

                            ColumnLayout {
                                anchors { fill: parent; margins: 10 }
                                spacing: 8
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: 8
                                    color: Theme.surface2
                                    clip: true
                                    ScreencopyView { anchors.fill: parent; captureSource: card.modelData; live: false }
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0
                                        Text {
                                            text: card.modelData.name
                                            color: Theme.text
                                            font { family: Theme.fontNum; pixelSize: Theme.fsLead; weight: Font.DemiBold }
                                        }
                                        Text {
                                            text: (card.modelData.model || "Display") + " · " + card.modelData.width + "×" + card.modelData.height
                                            color: Theme.muted
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                            font { family: Theme.font; pixelSize: Theme.fsCaption }
                                        }
                                    }
                                    Rectangle {
                                        Layout.preferredWidth: 18
                                        Layout.preferredHeight: 18
                                        radius: 9
                                        color: "transparent"
                                        border { width: card.on ? 5 : 2; color: card.on ? Theme.accent : Theme.dim }
                                    }
                                }
                            }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: win.screenName = card.modelData.name }
                        }
                    }
                }

                // Windows
                GridLayout {
                    visible: win.tab === "windows"
                    Layout.fillWidth: true
                    columns: 3
                    columnSpacing: 12
                    rowSpacing: 12
                    Repeater {
                        model: win.windows.slice(0, 9)
                        Rectangle {
                            id: wcard
                            required property var modelData
                            readonly property bool on: win.windowId === modelData.id
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 108
                            radius: 14
                            color: Theme.surface
                            border { width: 2; color: on ? Theme.accent : "transparent" }
                            ColumnLayout {
                                anchors { fill: parent; margins: 12 }
                                spacing: 4
                                Text {
                                    text: wcard.modelData.cls
                                    color: Theme.muted
                                    font { family: Theme.fontMono; pixelSize: Theme.fsBody }
                                }
                                Item { Layout.fillHeight: true }
                                Text {
                                    Layout.fillWidth: true
                                    text: wcard.modelData.title
                                    color: Theme.text
                                    elide: Text.ElideRight
                                    maximumLineCount: 2
                                    wrapMode: Text.Wrap
                                    font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.Medium }
                                }
                            }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: win.windowId = wcard.modelData.id }
                        }
                    }
                    Text {
                        visible: win.windows.length === 0
                        Layout.columnSpan: 3
                        text: "No windows to share"
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsLabel }
                    }
                }

                // Region
                Rectangle {
                    visible: win.tab === "region"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 130
                    radius: 14
                    color: Theme.surface
                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 10
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: win.regionLabel !== "" ? win.regionLabel : "No region selected"
                            color: win.regionLabel !== "" ? Theme.accent : Theme.muted
                            font { family: Theme.fontNum; pixelSize: Theme.fsLead; weight: Font.DemiBold }
                        }
                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: pick.implicitWidth + 28
                            Layout.preferredHeight: 36
                            radius: 10
                            color: Theme.surface3
                            Text {
                                id: pick
                                anchors.centerIn: parent
                                text: win.regionLabel !== "" ? "Select region again" : "Select region"
                                color: Theme.text
                                font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.Medium }
                            }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: { win.selecting = true; slurp.running = true } }
                        }
                    }
                }

                // Remember
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    radius: 12
                    color: Theme.surface
                    RowLayout {
                        anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                        spacing: 10
                        Rectangle {
                            Layout.preferredWidth: 18
                            Layout.preferredHeight: 18
                            radius: 5
                            color: win.remember ? Theme.accent : "transparent"
                            border { width: 2; color: win.remember ? Theme.accent : Theme.dim }
                            Icon { visible: win.remember; anchors.centerIn: parent; name: "check"; color: Theme.accentInk; font.pixelSize: Theme.fsBody }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: "Remember this choice for the app"
                            color: Theme.text
                            font { family: Theme.font; pixelSize: Theme.fsLabel }
                        }
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: win.remember = !win.remember }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Text {
                        Layout.fillWidth: true
                        text: "Enter to share · Esc to cancel"
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsBody }
                    }
                    Rectangle {
                        Layout.preferredWidth: 88
                        Layout.preferredHeight: 40
                        radius: 10
                        color: cancelHover.hovered ? Theme.surface3 : Theme.surface2
                        Text { anchors.centerIn: parent; text: "Cancel"; color: Theme.text; font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.Medium } }
                        HoverHandler { id: cancelHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: win.cancel() }
                    }
                    Rectangle {
                        Layout.preferredWidth: 110
                        Layout.preferredHeight: 40
                        radius: 10
                        color: Theme.accent
                        opacity: win.selection !== "" ? 1 : 0.4
                        Text { anchors.centerIn: parent; text: "Share"; color: Theme.accentInk; font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold } }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: win.confirm() }
                    }
                }
            }
        }
    }
}
