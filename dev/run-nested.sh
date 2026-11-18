#!/usr/bin/env bash
# Launch a nested Hyprland window running this shell.
set -euo pipefail

LEDGE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export LEDGE_DIR

# Optional: WALLPAPER=/abs/path.jpg overrides the bundled wallpaper (the shell draws it).
[ -n "${WALLPAPER:-}" ] && export LEDGE_WALLPAPER="$WALLPAPER"

# Own D-Bus session: the host's notification daemon (Caelestia) must not be touched,
# and our server needs to own org.freedesktop.Notifications in here.
# LEDGE_DEV makes lock/suspend/reboot/shutdown buttons log instead of acting.
export LEDGE_DEV=1
exec dbus-run-session -- Hyprland -c "$LEDGE_DIR/dev/hypr-dev.lua" "$@"
