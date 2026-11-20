pragma Singleton
import Quickshell
import Quickshell.Services.Pipewire
import QtQuick

// Screen sharing detection. A portal screencast shows up in PipeWire as a Video/Source node that is
// not a physical camera (v4l2, libcamera, bluez); the app consuming it is a Stream/Input/Video node.
// Camera-only use therefore does not count. Detection is by PipeWire properties and was only
// checked against a simulated share, not a real portal session.
Singleton {
    id: root

    // Dev mode only (qs ipc call share simulate ...): pretend a share is running.
    property var simulated: null

    // Share picker: directory handed over by dist/ledge-share-picker while a request is pending.
    property string pickerDir: ""
    signal confirmRequested()
    signal cancelRequested()

    readonly property var nodes: Pipewire.nodes.values
    PwObjectTracker { objects: root.nodes }

    function mediaClass(n) { return n.properties?.["media.class"] ?? "" }

    readonly property var sources: nodes.filter(n =>
        mediaClass(n) === "Video/Source" && !/^(v4l2|libcamera|bluez)/.test(n.properties?.["node.name"] ?? ""))
    readonly property var consumer: nodes.find(n => mediaClass(n) === "Stream/Input/Video") ?? null

    readonly property bool active: simulated !== null || sources.length > 0

    readonly property string app: simulated?.app
        ?? consumer?.properties?.["application.name"]
        ?? "An app"

    // Portal source names look like "xdph-streaming-<output>-<pid>"; fall back to a generic label.
    readonly property string target: {
        if (simulated) return simulated.target
        const n = sources[0]
        const d = n?.description || n?.properties?.["node.name"] || ""
        const m = d.match(/^xdph-streaming-(.+?)(?:-\d+)?$/)
        return m ? m[1] : "your screen"
    }

    // Ends the stream by removing its source node. The sharing app sees the capture stop.
    function stop() {
        if (simulated) { simulated = null; return }
        for (const n of sources) Quickshell.execDetached(["pw-cli", "destroy", String(n.id)])
    }
}
