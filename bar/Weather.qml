pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Current weather from wttr.in (location from the IP address, or LEDGE_WEATHER_LOCATION).
// Optional: `available` stays false without a network, and the overview hides the block.
Singleton {
    id: root

    readonly property string location: Quickshell.env("LEDGE_WEATHER_LOCATION") ?? ""
    property bool available: false
    property int temp: 0
    property string desc: ""
    property string icon: "partly_cloudy_day"

    // WWO weather codes (what wttr.in reports) to Material Symbols.
    function iconFor(code, night) {
        if (code === 113) return night ? "clear_night" : "sunny"
        if (code === 116) return night ? "partly_cloudy_night" : "partly_cloudy_day"
        if (code === 119 || code === 122) return "cloud"
        if ([143, 248, 260].includes(code)) return "foggy"
        if ([200, 386, 389, 392, 395].includes(code)) return "thunderstorm"
        if ([179, 227, 230, 323, 326, 329, 332, 335, 338, 368, 371].includes(code)) return "weather_snowy"
        if ([182, 185, 281, 284, 311, 314, 317, 320, 350, 362, 365, 374, 377].includes(code)) return "weather_mix"
        return "rainy"
    }

    function refresh() { if (!fetch.running) fetch.running = true }

    Process {
        id: fetch
        command: ["curl", "-fsS", "--max-time", "10", "https://wttr.in/" + encodeURIComponent(root.location) + "?format=j1"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const c = JSON.parse(text).current_condition[0]
                    const h = new Date().getHours()
                    root.temp = parseInt(c.temp_C)
                    root.desc = c.weatherDesc?.[0]?.value?.trim() ?? ""
                    root.icon = root.iconFor(parseInt(c.weatherCode), h < 6 || h >= 20)
                    root.available = !isNaN(root.temp)
                } catch (e) {}
            }
        }
        // Failed (offline): keep the last reading, try again sooner.
        onExited: code => { if (code !== 0) retry.start() }
    }
    Timer { id: retry; interval: 5 * 60 * 1000; onTriggered: root.refresh() }
    Timer { interval: 30 * 60 * 1000; running: true; repeat: true; onTriggered: root.refresh() }
    Component.onCompleted: refresh()
}
