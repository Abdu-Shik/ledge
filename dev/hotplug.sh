#!/usr/bin/env bash
# Simulate monitor hotplug in the nested Hyprland.
#   dev/hotplug.sh add [NAME]     # "plug in" a fake output (default TEST-1)
#   dev/hotplug.sh remove [NAME]  # "unplug" it
#   dev/hotplug.sh list           # show outputs of the nested instance
set -euo pipefail

host_sig="${HYPRLAND_INSTANCE_SIGNATURE:-}"
nested_sig="$(hyprctl instances -j | jq -r --arg h "$host_sig" '[.[] | select(.instance != $h)] | last | .instance // empty')"

if [[ -z "$nested_sig" ]]; then
    echo "No nested Hyprland found. Start it with dev/run-nested.sh" >&2
    exit 1
fi

cmd="${1:-list}"
name="${2:-TEST-1}"

case "$cmd" in
    add)    hyprctl -i "$nested_sig" output create headless "$name" ;;
    remove) hyprctl -i "$nested_sig" output remove "$name" ;;
    list)   hyprctl -i "$nested_sig" monitors ;;
    *)      echo "usage: $0 add|remove|list [NAME]" >&2; exit 2 ;;
esac
