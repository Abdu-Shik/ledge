import Quickshell
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.config
import qs.services

// One app's notifications in the drawer: the newest, and the rest behind "+N more".
Rectangle {
    id: group

    required property string app
    required property var drawer    // NotifCenter: replyKey, nowMs, close()
    property bool expanded: false

    readonly property var keys: Notifs.byApp[app] ?? []
    readonly property bool critical: keys.some(k => Notifs.byKey[k]?.urgency === NotificationUrgency.Critical)

    implicitHeight: col.implicitHeight + 24
    radius: 14
    color: Theme.surface
    border.width: critical ? 2 : 0
    border.color: Theme.attention

    HoverHandler { id: groupHover }

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: group.app + (group.keys.length > 1 ? " · " + group.keys.length : "")
                textFormat: Text.PlainText
                color: Theme.muted
                font { family: Theme.font; pixelSize: Theme.fsBody }
            }
            Text {
                visible: !groupHover.hovered
                text: group.keys.length ? Notifs.ago(Notifs.get(group.keys[0]), group.drawer.nowMs) : ""
                color: Theme.muted
                font { family: Theme.font; pixelSize: Theme.fsCaption }
            }
            // Clears the whole stack; replaces the time while hovering.
            Icon {
                visible: groupHover.hovered
                name: group.keys.length > 1 ? "clear_all" : "close"
                color: Theme.muted
                font.pixelSize: Theme.fsLead
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: Notifs.dismissApp(group.app) }
            }
        }

        Repeater {
            // Keys, not objects: rows (and a reply being typed) survive when the list changes.
            model: ScriptModel { values: group.expanded ? group.keys : group.keys.slice(0, 1) }

            ColumnLayout {
                id: entry
                required property string modelData
                required property int index
                readonly property var n: Notifs.get(modelData)
                readonly property bool replying: group.drawer.replyKey === modelData
                readonly property string shot: Capture.shotPath(n)
                // The app's actions, plus Reply when it supports that and Edit on our own screenshots.
                readonly property var buttons: {
                    const out = [...(n.actions ?? [])].filter(a => a.text !== "").map(a => ({ text: a.text, run: () => a.invoke() }))
                    if ((n.hasInlineReply ?? false) && !replying) out.push({ text: "Reply", run: () => group.drawer.replyKey = modelData })
                    if (shot !== "") out.push({ text: "Edit", run: () => { group.drawer.close(); Capture.edit(shot) } })
                    return out
                }
                Component.onDestruction: if (replying) group.drawer.replyKey = ""

                Layout.fillWidth: true
                spacing: 4

                Rectangle {
                    visible: entry.index > 0
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    Layout.bottomMargin: 6
                    Layout.preferredHeight: 1
                    color: Theme.border
                }
                RowLayout {
                    Layout.fillWidth: true
                    HoverHandler { id: rowHover }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: entry.n.summary
                        textFormat: Text.PlainText
                        color: Theme.text
                        font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.DemiBold }
                    }
                    Text {
                        visible: entry.index > 0 && !rowHover.hovered
                        text: Notifs.ago(entry.n, group.drawer.nowMs)
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsCaption }
                    }
                    Icon {
                        visible: group.keys.length > 1 && rowHover.hovered
                        name: "close"
                        color: Theme.muted
                        font.pixelSize: Theme.fsLead
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: Notifs.dismiss(entry.n) }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: entry.n.body
                    textFormat: Text.StyledText
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    color: Theme.textSoft
                    font { family: Theme.font; pixelSize: Theme.fsBody }
                }
                RowLayout {
                    Layout.topMargin: 4
                    visible: entry.buttons.length > 0
                    spacing: 8
                    Repeater {
                        model: entry.buttons
                        Rectangle {
                            required property var modelData
                            Layout.preferredHeight: 26
                            Layout.preferredWidth: actionLabel.implicitWidth + 22
                            radius: 13
                            color: Theme.bg
                            Text {
                                id: actionLabel
                                anchors.centerIn: parent
                                text: parent.modelData.text
                                color: Theme.text
                                font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium }
                            }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: parent.modelData.run() }
                        }
                    }
                }
                ReplyField {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    n: entry.n
                    open: entry.replying
                    onClosed: group.drawer.replyKey = ""
                    // Last: the app usually closes the notification, which destroys this row.
                    onSent: text => { const n = entry.n; group.drawer.replyKey = ""; n.sendInlineReply(text) }
                }
            }
        }

        Text {
            visible: group.keys.length > 1
            Layout.topMargin: 4
            text: group.expanded ? "Show less" : "+" + (group.keys.length - 1) + " more"
            color: Theme.accent
            font { family: Theme.font; pixelSize: Theme.fsBody; weight: Font.Medium }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: group.expanded = !group.expanded }
        }
    }
}
