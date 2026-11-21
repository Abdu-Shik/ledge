#!/bin/sh
# Session wrapper used by the ledge greeter: ledge-greeter-session <session Exec...>
#
# A session that just ended (e.g. Hyprland via terminate-session) leaves the user
# manager alive for a few seconds with graphical-session.target still active;
# gnome-session then aborts with "A graphical session is already running!".
# Stop the stale target first, then exec the real session.
#
# This lives in a file because greetd joins the launch command with plain spaces
# before handing it to the shell, so an inline `sh -c '<script>'` gets split apart.
timeout 10 systemctl --user stop graphical-session.target 2>/dev/null
exec "$@"
