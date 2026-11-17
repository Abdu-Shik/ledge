#!/usr/bin/env bash
# Launch a nested Hyprland window running this shell.
set -euo pipefail

LEDGE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export LEDGE_DIR

# Wallpaper for the nested session (hyprpaper needs an absolute path).
WALLPAPER="${WALLPAPER:-$LEDGE_DIR/assets/wallpaper.jpg}"
export LEDGE_WALLPAPER="$WALLPAPER"
export HYPRPAPER_CONF="${XDG_RUNTIME_DIR:-/tmp}/ledge-hyprpaper.conf"
printf 'wallpaper {\n    monitor =\n    path = %s\n    fit_mode = cover\n}\n' "$WALLPAPER" > "$HYPRPAPER_CONF"

# Own D-Bus session: the host's notification daemon (Caelestia) must not be touched,
# and our server needs to own org.freedesktop.Notifications in here.
# LEDGE_DEV makes lock/suspend/reboot/shutdown buttons log instead of acting.
export LEDGE_DEV=1
exec dbus-run-session -- Hyprland -c "$LEDGE_DIR/dev/hypr-dev.lua" "$@"
