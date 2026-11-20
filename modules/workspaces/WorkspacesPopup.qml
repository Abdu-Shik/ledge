import Quickshell
import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Effects
import qs.config
import qs.services

// 3x2 grid of workspace thumbnails: wallpaper with the real window layout, "N · apps" label,
// and a dashed Scratchpad tile.
GridLayout {
    id: root
    width: parent.width
    columns: 3
    columnSpacing: 10
    rowSpacing: 10

    // Window geometry is only fetched on demand.
    onVisibleChanged: if (visible) { Hyprland.refreshMonitors(); Hyprland.refreshToplevels() }

    Repeater {
        model: Prefs.bar.workspaceCount

        Rectangle {
            id: card
            required property int index
            readonly property int wsId: index + 1
            readonly property var ws: Hyprland.workspaces.values.find(w => w.id === wsId) ?? null
            readonly property bool active: Hyprland.focusedWorkspace?.id === wsId
            readonly property var windows: ws ? ws.toplevels.values : []
            // Window positions are global, so map them through this workspace's own monitor
            // (a workspace on another screen would otherwise land outside the thumbnail).
            // Monitor size is in pixels, window geometry in logical units: divide by the scale.
            readonly property var mon: ws?.monitor ?? Hyprland.focusedMonitor
            readonly property real monScale: mon?.scale || 1
            readonly property real monW: (mon?.width || 1920) / monScale
            readonly property real monH: (mon?.height || 1080) / monScale
            readonly property real monX: mon?.x ?? 0
            readonly property real monY: mon?.y ?? 0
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
            Layout.preferredHeight: 78 + 6 + 16 + 2 * 8
            radius: 14
            color: Theme.surface
            border.width: 2
            border.color: active ? Theme.accent : "transparent"

            // Inset = 2 px border + 6 px padding, as in the design.
            ColumnLayout {
                anchors { fill: parent; margins: 8 }
                spacing: 6

                // Thumbnail: wallpaper + a black miniature per window.
                Item {
                    id: thumb
                    Layout.fillWidth: true
                    Layout.preferredHeight: 78

                    // Rounded-corner mask: `clip` only cuts to the bounding box, not the radius.
                    Item {
                        id: thumbMask
                        anchors.fill: parent
                        layer.enabled: true
                        visible: false
                        Rectangle { anchors.fill: parent; radius: 9 }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 9
                        color: Theme.accentInk
                        opacity: card.windows.length === 0 ? 0.5 : 1
                        layer.enabled: true
                        layer.effect: MultiEffect { maskEnabled: true; maskSource: thumbMask }

                        Image {
                            anchors.fill: parent
                            visible: Theme.wallpaper !== ""
                            source: Theme.wallpaper !== "" ? "file://" + Theme.wallpaper : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: 320
                        }

                        // Windows map into a 4 px inset and each shrinks 2 px per side:
                        // 6 px to the thumbnail edge, ~4 px between windows (as in the design).
                        Item {
                            id: winArea
                            anchors { fill: parent; margins: 4 }

                            Repeater {
                                model: card.windows
                                Rectangle {
                                    required property var modelData
                                    readonly property var at: modelData.lastIpcObject?.at ?? [0, 0]
                                    readonly property var size: modelData.lastIpcObject?.size ?? [0, 0]
                                    visible: size[0] > 0
                                    x: (at[0] - card.monX) / card.monW * winArea.width + 2
                                    y: (at[1] - card.monY) / card.monH * winArea.height + 2
                                    width: Math.max(0, size[0] / card.monW * winArea.width - 4)
                                    height: Math.max(0, size[1] / card.monH * winArea.height - 4)
                                    radius: 4
                                    color: Qt.rgba(0, 0, 0, 0.75)
                                }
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

            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: Hypr.focusWorkspace(card.wsId) }
        }
    }

    // Scratchpad (special workspace)
    Item {
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: 78 + 6 + 16 + 2 * 8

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

        HoverHandler { id: padHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: Hypr.toggleScratchpad() }
    }
}
