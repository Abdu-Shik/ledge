#!/usr/bin/env bash
# Launch a nested Hyprland window running this shell.
set -euo pipefail

MYDE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export MYDE_DIR

# Wallpaper for the nested session (hyprpaper needs an absolute path).
WALLPAPER="${WALLPAPER:-$MYDE_DIR/assets/wallpaper.jpg}"
export MYDE_WALLPAPER="$WALLPAPER"
export HYPRPAPER_CONF="${XDG_RUNTIME_DIR:-/tmp}/myde-hyprpaper.conf"
printf 'wallpaper {\n    monitor =\n    path = %s\n    fit_mode = cover\n}\n' "$WALLPAPER" > "$HYPRPAPER_CONF"

# Own D-Bus session: the host's notification daemon (Caelestia) must not be touched,
# and our server needs to own org.freedesktop.Notifications in here.
# MYDE_DEV makes lock/suspend/reboot/shutdown buttons log instead of acting.
export MYDE_DEV=1
exec dbus-run-session -- Hyprland -c "$MYDE_DIR/dev/hypr-dev.lua" "$@"
