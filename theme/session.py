#!/usr/bin/env python3
"""Give Hyprland (ledge) and GNOME their own GTK theme settings.

    theme/session.py hyprland|gnome

Both desktops read the same gtk.css files and dconf keys. Run at login (Hyprland's startup, a
GNOME-only autostart entry), this puts away what the other desktop left there and brings back this
one's. Each desktop's set is kept in ~/.local/state/ledge/session-theme/<desktop>/, and `active`
there names the desktop the live files belong to: while it says gnome, apply.py and cursor.py
leave the live files and keys alone. Running it again for the active desktop does nothing.
"""

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

HOME = Path.home()
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME", HOME / ".config"))
STATE = Path(os.environ.get("XDG_STATE_HOME", HOME / ".local/state")) / "ledge/session-theme"
ACTIVE = STATE / "active"
DESKTOPS = ("hyprland", "gnome")
FILES = [f"{d}/{f}" for d in ("gtk-3.0", "gtk-4.0") for f in ("gtk.css", "thunar.css")]
INTERFACE = "/org/gnome/desktop/interface/"
KEYS = ("gtk-theme", "icon-theme", "cursor-theme", "cursor-size", "color-scheme")


def active() -> str:
    """The desktop the live files belong to; hyprland before the first swap."""
    try:
        name = ACTIVE.read_text().strip()
    except OSError:
        return "hyprland"
    return name if name in DESKTOPS else "hyprland"


def dconf(*args: str) -> str:
    return subprocess.run(["dconf", *args], capture_output=True, text=True, check=True).stdout.strip()


def save(desktop: str) -> None:
    store = STATE / desktop
    store.mkdir(parents=True, exist_ok=True)
    # "" = not set, so the default applies.
    keys = {k: dconf("read", INTERFACE + k) for k in KEYS}
    (store / "dconf.json").write_text(json.dumps(keys, indent=2) + "\n")
    for f in FILES:
        (store / f).unlink(missing_ok=True)
        if (CONFIG / f).exists():
            (store / f).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(CONFIG / f, store / f)


def restore(desktop: str) -> None:
    store = STATE / desktop
    for f in FILES:
        if (store / f).exists():
            (CONFIG / f).parent.mkdir(parents=True, exist_ok=True)
            tmp = CONFIG / (f + ".new")
            shutil.copy2(store / f, tmp)
            os.replace(tmp, CONFIG / f)
        else:
            (CONFIG / f).unlink(missing_ok=True)
    try:
        keys = json.loads((store / "dconf.json").read_text())
    except FileNotFoundError:  # first login: GNOME's defaults, but keep dark or light as it is
        keys = {k: "" for k in KEYS if k != "color-scheme"}
    for k, v in keys.items():
        if v:
            dconf("write", INTERFACE + k, v)
        else:
            dconf("reset", INTERFACE + k)


def main() -> int:
    if len(sys.argv) != 2 or sys.argv[1] not in DESKTOPS:
        print("usage: session.py hyprland|gnome", file=sys.stderr)
        return 2
    new, old = sys.argv[1], active()
    STATE.mkdir(parents=True, exist_ok=True)
    if new != old:
        save(old)
        restore(new)
    ACTIVE.write_text(new + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
