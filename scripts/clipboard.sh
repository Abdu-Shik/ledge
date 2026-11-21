#!/bin/sh
# Clipboard history picker: cliphist entries in fuzzel. The chosen one is copied back.
#   scripts/clipboard.sh          pick and copy
#   scripts/clipboard.sh delete   pick and remove from the history
# Bound in Hyprland's keybinds.lua (kbClipboard, kbClipboardDel). Needs cliphist, fuzzel, wl-copy.
pkill -x fuzzel && exit 0
if [ "$1" = delete ]; then
    cliphist list | fuzzel --dmenu --prompt='del > ' --placeholder='Delete from clipboard' | cliphist delete
else
    chosen=$(cliphist list | fuzzel --dmenu --placeholder='Type to search clipboard') || exit 0
    printf '%s' "$chosen" | cliphist decode | wl-copy
fi
