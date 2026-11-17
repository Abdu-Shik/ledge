pragma Singleton
import Quickshell
import QtQuick

// Pinned apps shared by the launcher grid and the dock. Each slot lists desktop-entry ids in
// order of preference; the first one that is installed wins, slots with none are skipped.
Singleton {
    readonly property var slots: [
        ["firefox", "chromium"],
        ["kitty", "foot"],
        ["org.gnome.Nautilus", "thunar", "nemo"],
        ["code-oss", "code"],
        ["com.obsproject.Studio"],
        ["mpv"],
        ["gnome-control-center", "xfce4-settings-manager"],
        ["org.telegram.desktop"]
    ]

    readonly property var pinned: {
        DesktopEntries.applications.values.length   // re-evaluate when the app list changes
        const out = []
        for (const slot of slots) {
            for (const id of slot) {
                const e = DesktopEntries.byId(id)
                if (e) { out.push(e); break }
            }
        }
        return out
    }

    // The dock shows the first seven.
    readonly property var dock: pinned.slice(0, 7)
}
