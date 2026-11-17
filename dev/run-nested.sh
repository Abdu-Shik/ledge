#!/usr/bin/env bash
# Launch a nested Hyprland window running this shell.
set -euo pipefail

MYDE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export MYDE_DIR

# Wallpaper for the nested session (hyprpaper needs an absolute path).
WALLPAPER="${WALLPAPER:-$MYDE_DIR/assets/wallpaper.jpg}"
export HYPRPAPER_CONF="${XDG_RUNTIME_DIR:-/tmp}/myde-hyprpaper.conf"
printf 'wallpaper {\n    monitor =\n    path = %s\n    fit_mode = cover\n}\n' "$WALLPAPER" > "$HYPRPAPER_CONF"

exec Hyprland -c "$MYDE_DIR/dev/hypr-dev.lua" "$@"
