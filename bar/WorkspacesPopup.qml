import Quickshell
import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes

// 3x2 grid of workspace thumbnails: wallpaper with the real window layout, "N · apps" label,
// and a dashed Scratchpad tile.
GridLayout {
    id: root
    width: parent.width
    columns: 3
    columnSpacing: 10
    rowSpacing: 10

    readonly property var monitor: Hyprland.focusedMonitor
    readonly property real monW: monitor?.width || 1920
    readonly property real monH: monitor?.height || 1080
    readonly property real monX: monitor?.lastIpcObject?.x ?? 0
    readonly property real monY: monitor?.lastIpcObject?.y ?? 0

    // Window geometry is only fetched on demand.
    onVisibleChanged: if (visible) Hyprland.refreshToplevels()

    Repeater {
        model: 5

        Rectangle {
            id: card
            required property int index
            readonly property int wsId: index + 1
            readonly property var ws: Hyprland.workspaces.values.find(w => w.id === wsId) ?? null
            readonly property bool active: Hyprland.focusedWorkspace?.id === wsId
            readonly property var windows: ws ? ws.toplevels.values : []
            readonly property string apps: {
                const seen = []
                for (const t of windows) {
                    const c = (t.lastIpcObject?.class ?? "").toLowerCase()
                    if (c !== "" && seen.indexOf(c) < 0) seen.push(c)
                }
                return seen.slice(0, 2).join(", ") + (seen.length > 2 ? "…" : "")
            }

            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.preferredHeight: 78 + 12 + 6 + 16
            radius: 14
            color: Theme.surface
            border.width: 2
            border.color: active ? Theme.accent : "transparent"
            opacity: windows.length === 0 && !active ? 0.9 : 1

            ColumnLayout {
                anchors { fill: parent; margins: 6 }
                spacing: 6

                // Thumbnail: wallpaper + a black miniature per window.
                Item {
                    id: thumb
                    Layout.fillWidth: true
                    Layout.preferredHeight: 78

                    Rectangle {
                        anchors.fill: parent
                        radius: 9
                        color: Theme.accentInk
                        clip: true
                        opacity: card.windows.length === 0 ? 0.5 : 1

                        Image {
                            anchors.fill: parent
                            visible: Theme.wallpaper !== ""
                            source: Theme.wallpaper !== "" ? "file://" + Theme.wallpaper : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: 320
                        }

                        Repeater {
                            model: card.windows
                            Rectangle {
                                required property var modelData
                                readonly property var at: modelData.lastIpcObject?.at ?? [0, 0]
                                readonly property var size: modelData.lastIpcObject?.size ?? [0, 0]
                                visible: size[0] > 0
                                x: (at[0] - root.monX) / root.monW * thumb.width
                                y: (at[1] - root.monY) / root.monH * thumb.height
                                width: size[0] / root.monW * thumb.width
                                height: size[1] / root.monH * thumb.height
                                radius: 4
                                color: Qt.rgba(0, 0, 0, 0.75)
                            }
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: card.wsId + " · " + (card.windows.length === 0 ? "empty" : card.apps)
                    color: card.windows.length === 0 ? Theme.muted : Theme.text
                    font { family: Theme.font; pixelSize: Theme.fsBody; weight: card.active ? Font.DemiBold : Font.Medium }
                }
            }

            HoverHandler { id: hover }
            TapHandler { onTapped: Hypr.focusWorkspace(card.wsId) }
        }
    }

    // Scratchpad (special workspace)
    Item {
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: 78 + 12 + 6 + 16

        Shape {
            id: dashed
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: padHover.hovered ? Theme.muted : Theme.dim
                strokeWidth: 2
                fillColor: "transparent"
                strokeStyle: ShapePath.DashLine
                dashPattern: [3, 3]
                PathSvg {
                    // Rounded rectangle inset by the stroke width, radius 14.
                    path: {
                        const w = dashed.width - 1, h = dashed.height - 1, r = 14, o = 1
                        return `M ${o + r} ${o} H ${w - r} A ${r} ${r} 0 0 1 ${w} ${o + r} V ${h - r} `
                             + `A ${r} ${r} 0 0 1 ${w - r} ${h} H ${o + r} A ${r} ${r} 0 0 1 ${o} ${h - r} `
                             + `V ${o + r} A ${r} ${r} 0 0 1 ${o + r} ${o} Z`
                    }
                }
            }
        }

        ColumnLayout {
            anchors { fill: parent; margins: 8 }
            spacing: 6
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Text {
                    anchors.centerIn: parent
                    text: "+"
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fsHeading; weight: Font.Medium }
                }
            }
            Text {
                Layout.fillWidth: true
                text: "Scratchpad"
                color: Theme.muted
                font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium }
            }
        }

        HoverHandler { id: padHover }
        TapHandler { onTapped: Hypr.toggleScratchpad() }
    }
}
