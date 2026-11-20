import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Polkit
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import qs.components
import qs.config
import qs.services

// Polkit authentication agent: "an app wants admin rights" prompts, styled like the lock screen
// (blurred wallpaper, glass panel, avatar, the same password pill). Opens on the focused screen.
// Only one agent can register per session, so polkit-gnome / hyprpolkitagent must not run.
Scope {
    id: root

    readonly property string user: Quickshell.env("USER") ?? ""
    readonly property var flow: agent.flow

    // Copied when a request starts so the text stays put while the prompt fades out.
    property string message: ""
    property string actionId: ""
    property var screen: null

    PolkitAgent {
        id: agent
        onAuthenticationRequestStarted: {
            root.message = flow?.message ?? ""
            root.actionId = flow?.actionId ?? ""
            const name = Hyprland.focusedMonitor?.name
            root.screen = Quickshell.screens.find(s => s.name === name) ?? Quickshell.screens[0]
            win.reveal = false
            field.text = ""
        }
    }

    Connections {
        target: root.flow
        function onAuthenticationFailed() { field.text = ""; win.reveal = false; shake.restart() }
    }

    PanelWindow {
        id: win
        screen: root.screen
        visible: agent.isActive || content.opacity > 0.01
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "ledge-polkit"
        WlrLayershell.keyboardFocus: agent.isActive ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        // Show the password in plain text (eye button). Every submit hides it again.
        property bool reveal: false
        readonly property var identity: root.flow?.selectedIdentity ?? null
        readonly property string who: identity?.string ?? root.user
        readonly property bool isMe: who === root.user
        readonly property bool ready: root.flow?.isResponseRequired ?? false
        // Between a submit and polkit's answer (or the next prompt after a failure).
        readonly property bool busy: agent.isActive && !ready && !(root.flow?.isCompleted ?? true)
        readonly property bool typing: field.text !== ""
        readonly property string supplementary: root.flow?.supplementaryMessage ?? ""
        readonly property bool statusIsError: !busy && ((root.flow?.failed ?? false) || (root.flow?.supplementaryIsError ?? false))
        readonly property bool capsWarn: Keyboard.caps && !busy
        readonly property string statusText: busy ? "Checking…"
            : supplementary !== "" ? supplementary
            : (root.flow?.failed ?? false) ? "Wrong password, try again"
            : capsWarn ? "Caps Lock is on"
            : typing ? "Press Enter to authenticate"
            : "Enter " + (isMe ? "your" : who + "'s") + " password to allow this"

        function submit() {
            if (!ready || field.text === "") return
            reveal = false
            root.flow.submit(field.text)
            field.text = ""
        }
        function cancel() { if (agent.isActive) root.flow?.cancelAuthenticationRequest() }

        Item {
            id: content
            anchors.fill: parent
            opacity: agent.isActive ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.ms(180); easing.type: Easing.OutCubic } }
            focus: true
            Keys.onEscapePressed: win.cancel()

            // Blurred, dimmed wallpaper, as on the lock screen.
            Image {
                id: wall
                anchors.fill: parent
                source: Theme.wallpaper !== "" ? "file://" + Theme.wallpaper : ""
                sourceSize.width: 640
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: false
            }
            MultiEffect {
                anchors.fill: parent
                source: wall
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 1
                blurMax: 64
                saturation: 0.15
            }
            Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.45) }
            // Clicks outside the panel do nothing (no accidental cancel while typing).
            MouseArea { anchors.fill: parent }

            Rectangle {
                id: panel
                anchors.centerIn: parent
                width: Math.min(460, parent.width - 64)
                height: col.implicitHeight + 72
                radius: 36
                color: Qt.rgba(12 / 255, 13 / 255, 16 / 255, 0.78)
                border { width: 1; color: Qt.rgba(1, 1, 1, 0.07) }
                scale: agent.isActive ? 1 : 0.94
                Behavior on scale { NumberAnimation { duration: Theme.ms(220); easing.type: Easing.OutBack } }

                // Wrong password: a short horizontal shake.
                transform: Translate { id: shakeT }
                SequentialAnimation {
                    id: shake
                    NumberAnimation { target: shakeT; property: "x"; to: -10; duration: Theme.ms(50) }
                    NumberAnimation { target: shakeT; property: "x"; to: 10; duration: Theme.ms(70) }
                    NumberAnimation { target: shakeT; property: "x"; to: -6; duration: Theme.ms(60) }
                    NumberAnimation { target: shakeT; property: "x"; to: 0; duration: Theme.ms(50) }
                }

                ColumnLayout {
                    id: col
                    anchors { top: parent.top; left: parent.left; right: parent.right; topMargin: 36; leftMargin: 36; rightMargin: 36 }
                    spacing: 0

                    // Shield badge
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 56
                        Layout.preferredHeight: 56
                        radius: 28
                        color: Theme.surface2
                        Icon {
                            anchors.centerIn: parent
                            name: "admin_panel_settings"
                            filled: true
                            color: Theme.accent
                            font.pixelSize: 28
                        }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 16
                        text: "Authentication required"
                        color: Theme.text
                        font { family: Theme.fontNum; pixelSize: Theme.fsHeading; weight: Font.DemiBold }
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.topMargin: 8
                        text: root.message
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        color: Theme.textSoft
                        font { family: Theme.font; pixelSize: Theme.fsLabel }
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        visible: root.actionId !== ""
                        text: root.actionId
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideMiddle
                        color: Theme.muted
                        font { family: Theme.fontMono; pixelSize: Theme.fsCaption }
                    }

                    // Avatar with the accent ring; ~/.face only when the identity is this user.
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 28
                        Layout.preferredWidth: 76
                        Layout.preferredHeight: 76
                        radius: 38
                        color: Theme.surface3
                        border { width: 2; color: Theme.accent }
                        Text {
                            anchors.centerIn: parent
                            visible: !win.isMe || avatar.status !== Image.Ready
                            text: win.who.slice(0, 1).toUpperCase()
                            color: Theme.accent
                            font { family: Theme.fontNum; pixelSize: 28; weight: Font.Medium }
                        }
                        Image {
                            id: avatar
                            anchors { fill: parent; margins: 3 }
                            source: "file://" + Quickshell.env("HOME") + "/.face"
                            sourceSize { width: 152; height: 152 }
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            visible: false
                        }
                        Rectangle {
                            id: avatarMask
                            anchors.fill: avatar
                            radius: width / 2
                            layer.enabled: true
                            visible: false
                        }
                        MultiEffect {
                            anchors.fill: avatar
                            visible: win.isMe && avatar.status === Image.Ready
                            source: avatar
                            maskEnabled: true
                            maskSource: avatarMask
                            maskThresholdMin: 0.5
                            maskSpreadAtMin: 1
                        }
                    }

                    // Name; with several allowed identities (e.g. wheel members) a click cycles them.
                    Row {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 12
                        spacing: 4
                        readonly property var ids: root.flow?.identities ?? []
                        Text {
                            text: win.identity?.displayName || win.who
                            color: Theme.text
                            font { family: Theme.font; pixelSize: Theme.fsTitle; weight: Font.Medium }
                        }
                        Icon {
                            visible: parent.ids.length > 1
                            anchors.verticalCenter: parent.verticalCenter
                            name: "unfold_more"
                            color: Theme.muted
                        }
                        HoverHandler { cursorShape: parent.ids.length > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor }
                        TapHandler {
                            enabled: parent.ids.length > 1
                            onTapped: {
                                const ids = parent.ids
                                const i = ids.indexOf(win.identity)
                                root.flow.selectedIdentity = ids[(i + 1) % ids.length]
                                field.forceActiveFocus()
                            }
                        }
                    }

                    // Password pill: same as the lock screen's.
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.topMargin: 20
                        Layout.preferredHeight: 52
                        radius: 26
                        color: Theme.surface2
                        border {
                            width: 1
                            color: win.statusIsError ? Theme.error
                                : win.capsWarn ? Theme.attention
                                : (win.typing && !win.busy) ? Theme.accent
                                : Theme.border
                        }
                        opacity: win.busy ? 0.6 : 1

                        RowLayout {
                            anchors { fill: parent; leftMargin: 18; rightMargin: 6 }
                            spacing: 10

                            Icon { name: "lock"; color: Theme.muted; font.pixelSize: 18 }

                            TextInput {
                                id: field
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                echoMode: win.reveal ? TextInput.Normal
                                    : (root.flow?.responseVisible ?? false) ? TextInput.Normal : TextInput.Password
                                passwordCharacter: "•"
                                color: Theme.text
                                enabled: win.ready
                                focus: true
                                clip: true
                                font { family: Theme.font; pixelSize: 18; letterSpacing: echoMode === TextInput.Normal ? 0.5 : 4 }
                                onAccepted: win.submit()
                                Keys.onEscapePressed: win.cancel()
                                onEnabledChanged: if (enabled) forceActiveFocus()

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: field.text === ""
                                    // polkit's prompt is usually "Password:"; keep ours unless it asks for something else.
                                    text: {
                                        const p = (root.flow?.inputPrompt ?? "").replace(/:\s*$/, "").trim()
                                        return p === "" || /^password$/i.test(p) ? "Password" : p
                                    }
                                    color: Theme.muted
                                    font { family: Theme.font; pixelSize: 15 }
                                }
                            }

                            // Eye: shows or hides the typed password.
                            Rectangle {
                                visible: win.typing
                                Layout.preferredWidth: 30
                                Layout.preferredHeight: 30
                                radius: 15
                                color: eyeHover.hovered ? Theme.border : "transparent"
                                Icon {
                                    anchors.centerIn: parent
                                    name: win.reveal ? "visibility_off" : "visibility"
                                    color: win.reveal ? Theme.accent : Theme.muted
                                    font.pixelSize: 18
                                }
                                HoverHandler { id: eyeHover; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: { win.reveal = !win.reveal; field.forceActiveFocus() } }
                            }

                            Rectangle {
                                visible: Keyboard.caps
                                Layout.preferredHeight: 22
                                Layout.preferredWidth: capsText.implicitWidth + 14
                                radius: 8
                                color: Theme.attention
                                Text {
                                    id: capsText
                                    anchors.centerIn: parent
                                    text: "CAPS"
                                    color: Theme.attentionInk
                                    font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.DemiBold }
                                }
                            }
                            Rectangle {
                                visible: Keyboard.multi
                                Layout.preferredHeight: 22
                                Layout.preferredWidth: badge.implicitWidth + 14
                                radius: 8
                                color: Theme.border
                                Text {
                                    id: badge
                                    anchors.centerIn: parent
                                    text: Keyboard.code
                                    color: Theme.muted
                                    font { family: Theme.fontNum; pixelSize: Theme.fsCaption; weight: Font.DemiBold }
                                }
                            }

                            Rectangle {
                                readonly property bool go: win.typing && win.ready
                                Layout.preferredWidth: 40
                                Layout.preferredHeight: 40
                                radius: 20
                                color: go ? Theme.accent : Theme.border
                                Icon {
                                    id: goIcon
                                    anchors.centerIn: parent
                                    name: win.busy ? "progress_activity" : "arrow_forward"
                                    color: parent.go ? Theme.accentInk : win.busy ? Theme.accent : Theme.muted
                                    font.pixelSize: Theme.fsIcon
                                    RotationAnimation on rotation {
                                        running: win.busy
                                        from: 0; to: 360; duration: 900
                                        loops: Animation.Infinite
                                        onRunningChanged: if (!running) goIcon.rotation = 0
                                    }
                                }
                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: win.submit() }
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.topMargin: 10
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: win.statusText
                        color: win.statusIsError ? Theme.error
                            : win.capsWarn ? Theme.attentionText
                            : Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fsBody }
                    }

                    // Cancel
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 20
                        Layout.preferredWidth: cancelText.implicitWidth + 40
                        Layout.preferredHeight: 40
                        radius: 20
                        color: cancelHover.hovered ? Theme.surface3 : Theme.surface2
                        Text {
                            id: cancelText
                            anchors.centerIn: parent
                            text: "Cancel"
                            color: Theme.textSoft
                            font { family: Theme.font; pixelSize: Theme.fsLabel; weight: Font.Medium }
                        }
                        HoverHandler { id: cancelHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: win.cancel() }
                    }
                }
            }
        }
    }
}
