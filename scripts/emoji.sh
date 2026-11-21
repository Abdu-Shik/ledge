#!/bin/sh
# Emoji picker: search data/emojis.txt (emojibase names and tags) in fuzzel, copy the emoji.
# Bound in Hyprland's keybinds.lua (kbEmoji). Needs fuzzel, wl-copy.
pkill -x fuzzel && exit 0
list="$(dirname "$(readlink -f "$0")")/../data/emojis.txt"
chosen=$(fuzzel --dmenu --placeholder='Type to search emojis' < "$list") || exit 0
printf '%s' "${chosen%% *}" | wl-copy
