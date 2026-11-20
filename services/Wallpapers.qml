pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import Qt.labs.folderlistmodel

// Current wallpaper (same on every screen), persisted in ~/.config/ledge/wallpaper.json.
// qs ipc call wallpaper set <path>
Singleton {
    id: root

    readonly property string bundled: Quickshell.shellPath("assets/wallpaper.jpg")
    readonly property string dir: Quickshell.env("HOME") + "/Pictures/Wallpapers"
    readonly property string stateDir: Quickshell.env("HOME") + "/.config/ledge"
    // LEDGE_WALLPAPER (dev) wins over the saved choice.
    readonly property string override: Quickshell.env("LEDGE_WALLPAPER") || ""

    property string saved: ""
    readonly property string current: override || saved || bundled
    readonly property alias folder: images

    function set(path) {
        if (!path) return
        saved = path
        Quickshell.execDetached(["mkdir", "-p", stateDir])
        stateFile.setText(JSON.stringify({ path }) + "\n")
    }

    FolderListModel {
        id: images
        folder: "file://" + root.dir
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.JPG", "*.JPEG", "*.PNG", "*.WEBP"]
        showDirs: false
        sortField: FolderListModel.Name
    }

    FileView {
        id: stateFile
        printErrors: false
        path: root.stateDir + "/wallpaper.json"
        blockLoading: true
        watchChanges: false
    }

    Component.onCompleted: {
        try { saved = JSON.parse(stateFile.text()).path ?? "" } catch (e) {}
    }
}
