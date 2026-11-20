pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// CPU / GPU / memory / disk / network readings for the Performance tab.
// Polls once a second, only while `active` is set.
Singleton {
    id: root

    property bool active: false
    readonly property int historyLength: 40

    // 0..1 usage, plus histories (oldest first) for the sparklines.
    property real cpu: 0
    property real gpu: 0
    property real cpuFreq: 0      // GHz, 0 = unknown
    property real cpuTemp: 0      // °C, 0 = unknown
    property real gpuTemp: 0
    property real memUsed: 0      // bytes
    property real memTotal: 0
    property real diskUsed: 0
    property real diskTotal: 0
    property real netDown: 0      // bytes/s
    property real netUp: 0
    property var cpuHistory: []
    property var gpuHistory: []
    property var downHistory: []
    property var upHistory: []

    readonly property real mem: memTotal > 0 ? memUsed / memTotal : 0
    readonly property real disk: diskTotal > 0 ? diskUsed / diskTotal : 0

    property var _prevCpu: null
    property var _prevNet: null
    property string cpuTempPath: ""
    property string gpuTempPath: ""
    readonly property string gpuBusyPath: "/sys/class/drm/card1/device/gpu_busy_percent"

    function _push(list, v) {
        const out = list.length >= historyLength ? list.slice(1) : list.slice()
        out.push(v)
        return out
    }

    function poll() {
        // FileView keeps its first read: reload each file so the numbers move.
        for (const f of [statFile, memFile, netFile, gpuFile, freqFile, cpuTempFile, gpuTempFile]) f.reload()
        // CPU: delta of the aggregate jiffies line.
        const f = statFile.text().split("\n")[0].trim().split(/\s+/).slice(1).map(Number)
        const idle = f[3] + f[4]
        const total = f.reduce((a, b) => a + b, 0)
        if (_prevCpu) {
            const dt = total - _prevCpu.total
            cpu = dt > 0 ? Math.max(0, Math.min(1, 1 - (idle - _prevCpu.idle) / dt)) : 0
            cpuHistory = _push(cpuHistory, cpu)
        }
        _prevCpu = { idle, total }

        // Memory
        const mi = {}
        for (const line of memFile.text().split("\n")) {
            const m = line.match(/^(\w+):\s+(\d+)/)
            if (m) mi[m[1]] = Number(m[2]) * 1024
        }
        memTotal = mi.MemTotal ?? 0
        memUsed = memTotal - (mi.MemAvailable ?? 0)

        // Network: sum of all non-loopback, non-docker interfaces.
        let rx = 0, tx = 0
        for (const line of netFile.text().split("\n").slice(2)) {
            const m = line.trim().match(/^([^:]+):\s*(.*)$/)
            if (!m || m[1] === "lo" || m[1].startsWith("docker") || m[1].startsWith("veth") || m[1].startsWith("br-")) continue
            const c = m[2].split(/\s+/).map(Number)
            rx += c[0]; tx += c[8]
        }
        const now = Date.now()
        if (_prevNet) {
            const s = (now - _prevNet.t) / 1000
            if (s > 0) {
                netDown = Math.max(0, (rx - _prevNet.rx) / s)
                netUp = Math.max(0, (tx - _prevNet.tx) / s)
                downHistory = _push(downHistory, netDown)
                upHistory = _push(upHistory, netUp)
            }
        }
        _prevNet = { rx, tx, t: now }

        // GPU + temperatures
        const g = parseInt(gpuFile.text())
        if (!isNaN(g)) { gpu = g / 100; gpuHistory = _push(gpuHistory, gpu) }
        const fq = parseInt(freqFile.text())
        cpuFreq = isNaN(fq) ? 0 : fq / 1e6
        const ct = parseInt(cpuTempFile.text())
        cpuTemp = isNaN(ct) ? 0 : ct / 1000
        const gt = parseInt(gpuTempFile.text())
        gpuTemp = isNaN(gt) ? 0 : gt / 1000

        if (!dfProc.running) dfProc.running = true
    }

    onActiveChanged: if (!active) { _prevCpu = null; _prevNet = null }

    Timer {
        interval: 1000
        repeat: true
        running: root.active
        triggeredOnStart: true
        onTriggered: root.poll()
    }

    FileView { id: statFile; path: "/proc/stat"; blockLoading: true; watchChanges: false }
    FileView { id: memFile; path: "/proc/meminfo"; blockLoading: true; watchChanges: false }
    FileView { id: netFile; path: "/proc/net/dev"; blockLoading: true; watchChanges: false }
    FileView { id: gpuFile; path: root.gpuBusyPath; blockLoading: true; watchChanges: false }
    FileView { id: freqFile; path: "/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq"; blockLoading: true; watchChanges: false; printErrors: false }
    FileView { id: cpuTempFile; path: root.cpuTempPath; blockLoading: true; watchChanges: false }
    FileView { id: gpuTempFile; path: root.gpuTempPath; blockLoading: true; watchChanges: false }

    // hwmon numbering changes between boots: find the sensors by name once.
    Process {
        running: true
        command: ["sh", "-c", "for h in /sys/class/hwmon/hwmon*; do echo \"$(cat $h/name) $h/temp1_input\"; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                for (const line of text.split("\n")) {
                    const [name, path] = line.split(" ")
                    if (name === "k10temp" || name === "coretemp") root.cpuTempPath = path
                    else if (name === "amdgpu") root.gpuTempPath = path
                }
            }
        }
    }

    Process {
        id: dfProc
        // Every real disk filesystem (/ and /home are separate partitions), each device once.
        command: ["df", "-B1", "-x", "tmpfs", "-x", "devtmpfs", "-x", "efivarfs", "-x", "vfat", "-x", "squashfs", "-x", "overlay",
                  "--output=source,used,size"]
        stdout: StdioCollector {
            onStreamFinished: {
                const seen = {}
                let used = 0, total = 0
                for (const line of text.trim().split("\n").slice(1)) {
                    const p = line.trim().split(/\s+/)
                    if (p.length < 3 || !p[0].startsWith("/") || seen[p[0]]) continue
                    seen[p[0]] = true
                    used += Number(p[1]); total += Number(p[2])
                }
                root.diskUsed = used; root.diskTotal = total
            }
        }
    }
}
