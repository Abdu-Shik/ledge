import QtQuick

// FillSlider bound to a PipeWire node; clicking the icon mutes it.
FillSlider {
    property var node: null
    property string iconOn: "volume_up"
    property string iconMuted: "volume_off"
    readonly property bool muted: node?.audio?.muted ?? false

    enabled: node !== null
    opacity: enabled ? 1 : 0.4
    value: node?.audio?.volume ?? 0
    off: muted
    icon: muted ? iconMuted : iconOn
    text: !node ? "No device" : muted ? "Muted" : Math.round(value * 100) + "%"
    onMoved: v => { if (node?.audio) node.audio.volume = v }
    onScrolled: d => { if (node?.audio) node.audio.volume = Math.max(0, Math.min(1, node.audio.volume + d * 0.05)) }
    onIconTapped: if (node?.audio) node.audio.muted = !node.audio.muted
}
