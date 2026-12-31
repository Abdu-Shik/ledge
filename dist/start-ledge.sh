#!/bin/sh
# Start ledge as a systemd user service with this Hyprland session's environment.
# Usage: start-ledge.sh [start|restart]   (start does nothing when ledge is already running)
#
# The environment goes to a private file only ledge.service reads, not to the systemd user
# manager, where it would leak into a later GNOME session.
set -eu
: "${HYPRLAND_INSTANCE_SIGNATURE:?run this inside Hyprland}"
verb=${1:-start}
umask 077
file=$XDG_RUNTIME_DIR/ledge.env
python3 -I - > "$file.tmp" <<'PY'
import os
skip = {"_", "PWD", "OLDPWD", "SHLVL", "INVOCATION_ID", "JOURNAL_STREAM", "NOTIFY_SOCKET",
        "MAINPID", "MANAGERPID", "SYSTEMD_EXEC_PID", "LISTEN_PID", "LISTEN_FDS"}
for k, v in os.environ.items():
    if k not in skip and k.isidentifier() and "\n" not in v:
        for c in '\\"$`':
            v = v.replace(c, "\\" + c)
        print(f'{k}="{v}"')
PY
mv -f "$file.tmp" "$file"
systemctl --user reset-failed ledge.service 2>/dev/null || true
exec systemctl --user "$verb" ledge.service
