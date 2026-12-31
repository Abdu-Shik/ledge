# ledge

A Quickshell desktop shell for Hyprland: three black notches (workspaces in the
top-left corner, a clock island in the center, status in the top-right corner)
with hover popups and hidden edge drawers.

Design canvas: https://claude.ai/artifact/9CtF28gk5mV5gmZfsherRh
UX checklist: [docs/de-checklist.md](docs/de-checklist.md)

## Layout

```
shell.qml        entry point: one bar per screen, plus the shell-wide windows
config/          Theme (colors, sizes, fonts)
services/        singletons holding state: audio, capture, notifications, popups, ...
components/      small reusable pieces: Icon, Tile, Ear, RingGauge, ...
modules/         one folder per surface: bar, island, status, launcher, lock, ...
greeter/         login greeter, a separate Quickshell config for greetd
dist/ dev/       install and switch scripts; nested-session tooling
```

Files import each other through Quickshell's `qs.*` modules (`import qs.services`,
`import qs.modules.island`); there are no qmldir files outside `greeter/`.

## Fonts

```sh
dev/install-fonts.sh       # Inter + Space Grotesk into ~/.local/share/fonts/ledge
```

Without them Qt falls back to Noto Sans. Icons need Material Symbols Rounded and the
clipboard rows need JetBrainsMono Nerd Font (both from your distro packages).

## Colors

Install `matugen` (`pacman -S matugen`) for a palette that follows the wallpaper.
It is regenerated on every wallpaper change and cached in `~/.config/ledge/colors.json`.
Without matugen, or with `LEDGE_STATIC_COLORS=1`, the built-in palette is used.
Warning, error and recording colors stay fixed.

`theme/apply.py` then colours the rest of the desktop from the same palette (needs
`python-materialyoucolor`; Discord themes also need `dart-sass`):

- the terminal: `~/.local/state/ledge/sequences.txt`, sent to open terminals and replayed by new
  shells (`cat ~/.local/state/ledge/sequences.txt` in your shell's startup; skip it when
  `$TERM_PROGRAM` is `vscode`, as ledge skips VS Code terminals too);
- Hyprland: `~/.config/hypr/scheme/current.lua`, then a reload, so window borders follow;
- apps, when installed: GTK and Thunar, Qt (qtengine, `ledge.colors`), btop (theme `ledge`),
  htop, nvtop, cava, fuzzel, Discord clients, Zed, Spotify (spicetify), Warp, Pandora.

GNOME reads the same GTK files and dconf keys. To keep ledge's colours out of it, run
`theme/session.py hyprland` in Hyprland's startup before ledge, and `theme/session.py gnome` from
an autostart entry with `OnlyShowIn=GNOME;`. Each desktop then keeps its own set. In GNOME, let
the shell's startup print `theme/gnome-sequences.txt` instead of `sequences.txt`: it sets only
colours 16-18 and leaves the terminal's own theme.

The templates in `theme/templates` come from Caelestia's CLI (GPL-3.0, see the NOTICE there).

## Keybindings

The shell binds nothing itself. It registers Hyprland global shortcuts named `ledge:<name>`
(launcher, status, notifications, overviewNext, lock, screenshot, record, brightnessUp, media...;
`hyprctl globalshortcuts` lists them) and `dist/keybinds.lua` binds them using the key names from
your `variables.lua`. Setup steps are in that file's header.

## Develop in a nested Hyprland

```sh
dev/run-nested.sh          # opens a Hyprland window running this shell
```

Inside the nested session the modifier is **ALT** (the host keeps SUPER):

| Keys        | Action                 |
|-------------|------------------------|
| ALT+Return  | kitty terminal         |
| ALT+Q       | close window           |
| ALT+1..5    | switch workspace       |
| ALT+R       | restart the shell      |

QML reloads automatically on save. Logs: run `qs log -p shell.qml` from a
terminal inside the nested session.

### Lock crash recovery

The compositor keeps the session locked if the shell dies. While locked, the shell keeps a marker
file in `$XDG_RUNTIME_DIR` (`ledge-locked-<wayland display>`); a restarted shell (the systemd unit
does this) finds it and takes the lock again, so the password prompt comes back. This needs
`misc { allow_session_lock_restore = true }` in the Hyprland config (set in `dev/hypr-dev.lua`;
add it to your own config too). Without it Hyprland rejects the new lock client and shows its
"lockscreen app died" screen; recover from a TTY with `hyprctl eval 'hl.clear_crashed_lockscreen()'`.

### Popups

Hovering a notch grows it into its popup (workspaces, island, quick settings).

Closed, the island shows the date and time plus up to two indicators (screen share, audio,
charging, in that priority). Volume, brightness and caps lock changes, and a Bluetooth device
connecting, take over the notch for about two seconds; the bottom OSD pill only appears over
fullscreen windows. The overview tab's weather comes from wttr.in (located by IP address, or set
`LEDGE_WEATHER_LOCATION`) and is hidden when offline.
Force one open without the mouse, from a terminal in the nested session:

```sh
qs ipc -p shell.qml call popups toggle workspaces   # or: island, status
qs ipc -p shell.qml call popups close
qs ipc -p shell.qml call popups query "de-check"    # open the launcher with a search
qs ipc -p shell.qml call popups detail wifi         # or: bluetooth, sound, power, none (page in status)
```

The nested window only renders while it is visible on the host. Put it on the
host workspace you are looking at before screenshotting it (`grim` hangs otherwise).

### Screen-share picker

`dist/ledge-share-picker` replaces `hyprland-share-picker` in xdg-desktop-portal-hyprland: it asks the
running shell to show the picker dialog (screen, window or region) and prints the choice back to the
portal. It falls back to the stock picker when the shell is not running. Enable it in
`~/.config/hypr/xdph.conf`, then restart the portal:

```
screencopy {
    custom_picker_binary = /home/you/Projects/ledge/dist/ledge-share-picker
}
```

Test without a portal: run the script in the session (set `XDPH_WINDOW_SHARING_LIST` for windows),
then `qs ipc -p shell.qml call share confirm|cancel`. Region needs `slurp`.

### Window overview / switcher

A grid of live window previews on the focused monitor. Bind Alt+Tab to `overview next` and
Alt+Shift+Tab to `overview prev` (opens it and moves the selection), then press Enter or click a
card to focus that window; Esc or a click outside closes it. Hyprland gives no key-release events,
so releasing Alt does not confirm.

```sh
qs ipc -p shell.qml call overview next      # or: prev, confirm
qs ipc -p shell.qml call popups toggle overview
```

### Screenshots, recording, color picker

`dist/keybinds.lua` binds these (Print = screen, SUPER+SHIFT+S = region, SUPER+SHIFT+ALT+S = window,
CTRL+ALT+R = record, SUPER+ALT+R = record with system sound, SUPER+SHIFT+ALT+R = record a region,
SUPER+SHIFT+C = colour picker). "Screen" means the focused monitor. Notifications: "Screenshot saved"
(with preview), "Recording started" / "Recording saved" / "Recording failed", "Copied #hex".
No Caelestia tools involved. Or run them by hand:

```sh
qs ipc -p shell.qml call capture screenshot region   # or: screen, window  (-> ~/Pictures/Screenshots, clipboard)
qs ipc -p shell.qml call capture record region       # or: screen; run again (or `capture stop`) to finish
qs ipc -p shell.qml call capture pick                # hyprpicker, copies the hex colour
```

"Edit" on a screenshot notification opens it in `swappy`; closing swappy saves `<name>_edited.png` next
to the original and copies it to the clipboard.

Needs `grim`, `slurp`, `swappy`, `wl-clipboard`, `wf-recorder`, `hyprpicker`, `jq`. A red dot in the status
notch shows while recording; click it to stop.

### Notifications

The shell is the notification daemon (`services/Notifs.qml`, toasts in `modules/notifications/Toasts.qml`).
The nested session runs on its own D-Bus (`dbus-run-session`), so it never touches the
host's notification service. Send test notifications to it with the nested bus address:

```sh
qpid=$(pgrep -f "qs -p $PWD/shell.qml")
addr=$(tr '\0' '\n' < /proc/$qpid/environ | grep ^DBUS_SESSION_BUS_ADDRESS= | cut -d= -f2-)
DBUS_SESSION_BUS_ADDRESS=$addr notify-send -a App "Title" "Body"
```

Careful: `notify-send -A` blocks until an action is clicked; wrap it in `timeout 3`.

```sh
qs ipc -p shell.qml call notifs clear
qs ipc -p shell.qml call notifs dnd true
```

`LEDGE_DEV=1` (set by `dev/run-nested.sh`) makes the lock/suspend/restart/shut down
buttons only log, so testing can never act on the real machine.

The drawer groups notifications by app. The newest 100, up to 7 days old, are kept across restarts in
`~/.local/state/ledge/notifications.json` (mode 600, not encrypted); Settings › Notifications › Keep
history after restart turns that off and deletes the file. Set `XDG_STATE_HOME` to test without it.

### Fake monitor hotplug

From the host session, while the nested one is running:

```sh
dev/hotplug.sh add TEST-1      # plug in
dev/hotplug.sh remove TEST-1   # unplug
dev/hotplug.sh list
```

Not testable nested: real DPMS, brightness, lid switch, suspend, the GPU/HDMI path.

## Autostart (systemd user service)

`dist/ledge.service` runs the shell under systemd, which restarts it whenever it dies (max 5
restarts per 30 s). Only one shell should own the notification service and the bar, so stop any
other shell first.

```sh
mkdir -p ~/.config/systemd/user
ln -sf "$PWD/dist/ledge.service" ~/.config/systemd/user/ledge.service
systemctl --user daemon-reload
dist/start-ledge.sh                        # start now, from inside Hyprland
systemctl --user restart ledge             # or: stop
journalctl --user -u ledge -f              # logs, including Qt's own errors
```

Run `dist/start-ledge.sh restart` from Hyprland's startup (`hl.on("hyprland.start", ...)`) instead of
enabling the unit, which would start ledge in every desktop. The script hands Hyprland's environment
to the service. Apps opened from ledge keep running when it restarts. `qs kill` only restarts the
shell; use `systemctl --user stop ledge` to stop it.

The unit assumes the repo is at `~/Projects/ledge`; edit `ExecStart` otherwise.

## Lockscreen

`qs ipc call session lock`, the power-menu button, or `loginctl lock-session` lock every screen
(PAM `login` service). In the nested session (`LEDGE_DEV=1`) `qs ipc call session unlockDev`
unlocks without a password; it does nothing outside dev mode.
