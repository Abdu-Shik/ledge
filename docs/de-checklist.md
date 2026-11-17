# Quickshell DE — UX Checklist

Legend: **[shell]** = built in QML · **[sys]** = handled by compositor/portal/daemon, shell only surfaces or controls it.

Priority items are marked ⭐ (do these first for a daily-drivable desktop).

---

## 1. Displays & outputs (HDMI / DP)

- [ ] ⭐ **[shell]** Hotplug: per-screen bars via `Variants { model: Quickshell.screens }` — no crash, no duplicates
- [ ] ⭐ **[shell]** Display settings UI
  - [ ] Modes: extend / mirror / external only / internal only (Win+P style)
  - [ ] Resolution, refresh rate, scale, transform per output
  - [ ] Arrangement (drag monitors to set position)
  - [ ] VRR and 10-bit toggles
- [ ] **[sys]** Apply via `hyprctl eval` / `hl.monitor(...)` and persist to config
- [ ] ⭐ **[shell]** "Keep these settings?" 15s auto-revert after mode change
- [ ] **[shell]** Lid close: external connected → disable internal panel (clamshell); nothing connected → suspend
- [ ] **[sys]** Move workspaces off unplugged monitor; restore on replug
- [ ] ⭐ **[shell]** Lockscreen survives hotplug — new monitor while locked gets a lock surface, never an unlocked desktop
- [ ] **[sys]** Fractional scaling + XWayland scaling (no blurry X11 apps)
- [ ] **[shell]** Per-monitor wallpaper
- [ ] **[shell]** Night light (`hyprsunset`)
- [ ] **[shell]** Brightness: `brightnessctl` (laptop), `ddcutil` (external via DDC/CI)

## 2. Screen sharing / screencast

- [ ] ⭐ **[sys]** `xdg-desktop-portal-hyprland` + `xdg-desktop-portal-gtk` installed; `pipewire` + `wireplumber` running
- [ ] ⭐ **[sys]** `XDG_CURRENT_DESKTOP=Hyprland` set and imported into systemd/dbus env
- [ ] **[shell]** Share picker: whole monitor / single window / region (replace XDPH default if wanted)
- [ ] **[shell]** Bar indicator while screen, mic, or camera is in use (PipeWire node list)
- [ ] **[shell]** Auto do-not-disturb while sharing
- [ ] **[sys]** App support: Chrome PipeWire capturer, Discord/Electron Wayland flags, OBS PipeWire source
- [ ] **[sys]** Remote desktop if wanted (`wayvnc` or RDP portal)

## 3. Audio

- [ ] ⭐ **[shell]** Volume + mute for output and mic, with OSD on key press
- [ ] ⭐ **[shell]** Output/input device picker — offer switch when HDMI/DP audio sink appears
- [ ] **[shell]** Per-app volume (PipeWire nodes)
- [ ] **[shell]** Media controls via MPRIS (play/pause, track info, art)
- [ ] **[sys]** Bluetooth profile switching (A2DP vs HFP)

## 4. Input

- [ ] **[shell]** Keyboard layout indicator + switcher
- [ ] **[sys]** Touchpad: tap-to-click, natural scroll, gestures
- [ ] **[shell]** Mouse/touchpad sensitivity settings UI
- [ ] **[shell]** Caps Lock / Num Lock OSD
- [ ] **[sys]** Input method (fcitx5 / IBus) if non-Latin input needed

## 5. Network & connectivity

- [ ] **[shell]** Wi-Fi list, connect, password prompt, saved networks (NetworkManager via `nmcli` or D-Bus)
- [ ] **[shell]** Ethernet, VPN, hotspot status
- [ ] **[shell]** Bluetooth: pair, connect, device battery (`Quickshell.Bluetooth`)
- [ ] **[shell]** Airplane mode

## 6. Power

- [ ] **[shell]** Battery: %, time remaining, charging state, low-battery warning (UPower)
- [ ] **[shell]** Power profiles (`power-profiles-daemon`)
- [ ] **[shell]** Power menu: lock, logout, suspend, hibernate, reboot, shutdown — with confirmation
- [ ] ⭐ **[sys]** `hypridle` chain: dim → lock → DPMS off → suspend
- [ ] **[sys]** Idle inhibit during video playback and screen sharing
- [ ] **[sys]** Lock before suspend (no desktop flash on resume)

## 7. Session security

- [ ] ⭐ **[shell]** Lockscreen (`WlSessionLock`): PAM auth, optional fingerprint, every monitor, never fails open on crash
- [ ] ⭐ **[sys]** Polkit agent (`Quickshell.Services.Polkit` or `hyprpolkitagent`)
- [ ] **[sys]** Keyring (`gnome-keyring` / KWallet) unlocked at login
- [ ] **[sys]** Display manager, or TTY autologin + lock

## 8. Notifications

- [ ] **[shell]** `NotificationServer`: popups, actions, images, urgency levels
- [ ] **[shell]** Notification center: history, clear, group by app
- [ ] **[shell]** Do-not-disturb (manual + auto on fullscreen / screen share)

## 9. Launcher & window management

- [ ] **[shell]** App launcher from `.desktop` files (`DesktopEntries`) with fuzzy search
- [ ] **[shell]** Workspaces indicator, window title, special workspaces / scratchpad
- [ ] **[shell]** Overview / alt-tab with live previews (`ScreencopyView`)
- [ ] **[shell]** System tray (`SystemTray`) including menus
- [ ] **[shell]** Clipboard history (`cliphist`) + emoji picker

## 10. Screenshots & recording

- [ ] **[shell]** Region / window / full-screen capture (`grim` + `slurp` or Quickshell screencopy)
- [ ] **[shell]** Annotate, copy to clipboard, save to file, notification with preview
- [ ] **[shell]** Screen recording (`wf-recorder` / `gpu-screen-recorder`) + recording indicator
- [ ] **[shell]** Color picker (`hyprpicker`)

## 11. Look & consistency

- [ ] **[sys]** GTK + Qt theme, icon theme, cursor theme and size (`hyprcursor` + XCursor fallback)
- [ ] **[shell]** Light/dark switching; optional Material You colors from wallpaper
- [ ] **[shell]** Animations + reduce-motion option
- [ ] **[sys]** Fonts with fallbacks (emoji, CJK)

## 12. Settings & system

- [ ] **[shell]** Single settings app/panel tying everything together
- [ ] **[shell]** Date/time + calendar popup, timezone
- [ ] **[shell]** Removable drives: mount/unmount + notify (`udisks2`)
- [ ] **[shell]** Updates indicator (pacman / AUR count)
- [ ] **[sys]** Default apps (`xdg-mime`), file manager integration

## 13. Reliability

- [ ] **[shell]** One broken widget never kills the whole shell — isolate components, handle missing services
- [ ] ⭐ **[sys]** Autostart as systemd user service with `Restart=on-failure`
- [ ] **[shell]** Fast startup, low idle CPU — prefer D-Bus/events over polling `Process` loops
- [ ] **[shell]** Hybrid/multi-GPU: test hotplug on both GPUs (external ports often wired to dGPU)
