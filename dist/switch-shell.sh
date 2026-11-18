#!/usr/bin/env bash
# Switch the running session between the Caelestia shell and ledge, and back.
#   dist/switch-shell.sh ledge       stop Caelestia, start ledge, load the ledge keybinds
#   dist/switch-shell.sh caelestia   stop ledge, start Caelestia (the rollback)
# Needs the hooks in ~/.config/hypr/hyprland/{keybinds,execs}.lua that read vars.shell
# (set through ~/.config/caelestia/hypr-vars.lua).
set -euo pipefail

target="${1:-}"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
vars="$HOME/.config/caelestia/hypr-vars.lua"

case "$target" in ledge | caelestia) ;; *) echo "usage: $0 ledge|caelestia" >&2; exit 2 ;; esac

# vars.shell: remove any old line, then add ours before the closing brace.
python3 - "$vars" "$target" <<'PY'
import re, sys
path, target = sys.argv[1:3]
s = open(path).read()
s = re.sub(r'^[ \t]*shell[ \t]*=.*\n', '', s, flags=re.M)
i = s.rindex('}')
s = s[:i] + f'\n    -- Which shell owns the session: "caelestia" or "ledge" (dist/switch-shell.sh)\n    shell = "{target}",\n' + s[i:]
open(path, 'w').write(s)
PY

if [ "$target" = ledge ]; then
    qs -c caelestia kill 2>/dev/null || true
    # ledge is the polkit agent now; only one agent can register.
    pkill -f polkit-gnome-authentication-agent-1 2>/dev/null || true
    sleep 0.5
    hyprctl reload
    setsid qs -p "$root/shell.qml" -d >/dev/null 2>&1
else
    qs -p "$root/shell.qml" kill 2>/dev/null || true
    sleep 0.5
    hyprctl reload
    setsid caelestia shell -d >/dev/null 2>&1
    setsid /usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1 >/dev/null 2>&1 &
fi
echo "switched to $target"
