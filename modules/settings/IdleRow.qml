import QtQuick
import qs.config
import qs.services

// One idle step: Auto (the built-in time), four choices in minutes, or Never.
SettingRow {
    id: idleRow
    property string key         // in Prefs.power
    property int auto           // s
    property var minutes: []
    readonly property int value: Prefs.power[key]
    description: value < 0 ? "Auto: after " + Idle.span(auto) + "." : ""
    Segmented {
        readonly property var values: [-1, ...idleRow.minutes, 0]
        options: values.map(m => m < 0 ? "Auto" : m === 0 ? "Never" : Idle.span(m * 60))
        index: values.indexOf(idleRow.value)
        onPicked: i => Prefs.power[idleRow.key] = values[i]
    }
}
