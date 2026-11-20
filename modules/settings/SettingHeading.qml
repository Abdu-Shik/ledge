import QtQuick
import QtQuick.Layouts
import qs.config

// Small caps group label above a run of SettingRows.
Text {
    Layout.fillWidth: true
    Layout.topMargin: 12
    Layout.leftMargin: 2
    font { family: Theme.font; pixelSize: Theme.fsCaption; weight: Font.DemiBold; capitalization: Font.AllUppercase; letterSpacing: 0.9 }
    color: Theme.muted
}
