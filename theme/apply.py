#!/usr/bin/env python3
"""Colour the rest of the desktop from ledge's palette.

    theme/apply.py <palette>

<palette> is the JSON services/Colors.qml passes (also saved as ~/.config/ledge/greeter-colors.json),
or a path to such a file: {"source": wallpaper, "scheme": {role: "#hex"}},
the dark Material scheme from matugen with snake_case role names (plus source_color), after a
fixed accent from Settings is applied. From it this script derives the extra colours the app
templates use (16 terminal colours, Catppuccin-style named colours, KDE link colours, …), then
writes:

  ~/.local/state/ledge/sequences.txt   terminal colours as OSC sequences, also sent to every
                                       open terminal (fish replays the file in new shells)
  ~/.config/hypr/scheme/current.lua    Hyprland's colour table (borders, groups, shadows);
                                       prints "hypr-changed" when it changed
  ~/.local/share/icons/ledge-cursor     link to the prebuilt cursor variant for the chosen style
                                       and the palette (cursor/cursor.py); `--cursor` builds them,
                                       `--cursor-pick <style> <size> <primary>` applies a Settings change
  templates/*                          GTK, Thunar, Qt (qtengine), btop, htop, nvtop, cava,
                                       fuzzel, Discord clients, Zed, Spotify, Warp, Pandora

An app's file is written only when the app (or its config folder) exists. Needs
python-materialyoucolor; Discord also needs dart-sass. The templates come from Caelestia's CLI
(GPL-3.0, see templates/NOTICE).
"""

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from materialyoucolor.blend import Blend
from materialyoucolor.hct import Hct
from materialyoucolor.utils.math_utils import difference_degrees, rotation_direction, sanitize_degrees_double

HOME = Path.home()
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME", HOME / ".config"))
DATA = Path(os.environ.get("XDG_DATA_HOME", HOME / ".local/share"))
STATE = Path(os.environ.get("XDG_STATE_HOME", HOME / ".local/state")) / "ledge"
TEMPLATES = Path(__file__).resolve().parent / "templates"


# --- Colour maths -----------------------------------------------------------------------------

def hct(hex_: str) -> Hct:
    return Hct.from_int(int("0xFF" + hex_.lstrip("#"), 16))


def to_hex(c: Hct) -> str:
    return f"{c.to_int() & 0xFFFFFF:06x}"


def harmonize(c: Hct, toward: Hct, rotation: float, max_degrees: float, tone_boost: float) -> Hct:
    """Turn `c` toward `toward`'s hue by `rotation` of the gap (at most `max_degrees`)."""
    gap = difference_degrees(c.hue, toward.hue)
    turn = min(gap * rotation, max_degrees)
    hue = sanitize_degrees_double(c.hue + turn * rotation_direction(c.hue, toward.hue))
    return Hct.from_hct(hue, c.chroma, min(100, c.tone * (1 + tone_boost)))


def mix(a: Hct, b: Hct, w: float) -> Hct:
    return Hct.from_int(Blend.cam16_ucs(a.to_int(), b.to_int(), w))


def darken(c: Hct, amount: float) -> Hct:
    diff = c.tone * amount
    return Hct.from_hct(c.hue, c.chroma - diff / 5, c.tone - diff)


# Terminal base: gruvbox dark (colours 0, 7, 8 and 15 are then replaced by the palette's
# neutrals, see build). Its hues are turned toward the wallpaper by half the gap, at most
# 15°, so red still reads as red (Caelestia turned them 80%, up to 100°: everything went green).
TERM_BASE = ["282828", "CC241D", "98971A", "D79921", "458588", "B16286", "689D6A", "A89984",
             "928374", "FB4934", "B8BB26", "FABD2F", "83A598", "D3869B", "8EC07C", "EBDBB2"]
NAMED_BASE = {  # Catppuccin Mocha
    "rosewater": "f5e0dc", "flamingo": "f2cdcd", "pink": "f5c2e7", "mauve": "cba6f7",
    "red": "f38ba8", "maroon": "eba0ac", "peach": "fab387", "yellow": "f9e2af",
    "green": "a6e3a1", "teal": "94e2d5", "sky": "89dceb", "sapphire": "74c7ec",
    "blue": "89b4fa", "lavender": "b4befe",
}
KDE_BASE = {"klink": "2980b9", "kvisited": "9b59b6", "knegative": "da4453",
            "kneutral": "f67400", "kpositive": "27ae60"}


def camel(name: str) -> str:
    return re.sub(r"_([a-z])", lambda m: m.group(1).upper(), name)


def build(scheme: dict[str, str]) -> dict[str, str]:
    """Material roles (snake_case "#hex") -> every colour name the templates use (camelCase hex)."""
    c = {camel(k): v.lstrip("#").lower() for k, v in scheme.items() if isinstance(v, str) and v.startswith("#")}
    source = hct(c.get("sourceColor", c["primary"]))

    # Roles matugen does not produce; templates rarely use them.
    for role in "primary", "secondary", "tertiary", "error":
        c.setdefault(role + "Dim", c[role])
    c.setdefault("primaryPaletteKeyColor", to_hex(source))
    for role in "secondary", "tertiary":
        c.setdefault(role + "PaletteKeyColor", c[role])
    c.setdefault("neutralPaletteKeyColor", c["outline"])
    c.setdefault("neutralVariantPaletteKeyColor", c["outlineVariant"])

    for i, base in enumerate(TERM_BASE):
        c[f"term{i}"] = to_hex(harmonize(hct(base), source, 0.5, 15, 0.35 if i < 8 else 0.2))
    # Black, white and the two greys come from the palette's neutrals: gruvbox's are warm cream,
    # which reads orange next to a cool wallpaper (fastfetch labels, prompts, plain text).
    c.update(term0=c["surfaceContainerHighest"], term7=c["onSurfaceVariant"],
             term8=c["outline"], term15=c["onSurface"])
    for name, base in NAMED_BASE.items():
        c[name] = to_hex(harmonize(hct(base), source, 0.5, 15, 0.05))
    primary, sel = hct(c["primary"]), hct(c["onPrimaryFixedVariant"])
    for name, base in KDE_BASE.items():
        c[name] = to_hex(harmonize(hct(base), primary, 0.8, 100, 0.1))
        c[name + "Selection"] = to_hex(harmonize(hct(base), sel, 0.8, 100, 0.1))

    # Catppuccin-style surface names some templates still use.
    surface, outline = hct(c["surface"]), hct(c["outline"])
    c["text"] = c["onBackground"]
    c["subtext1"] = c["onSurfaceVariant"]
    c["subtext0"] = c["outline"]
    for name, w in ("overlay2", .86), ("overlay1", .71), ("overlay0", .57), ("surface2", .43), ("surface1", .29), ("surface0", .14):
        c[name] = to_hex(mix(surface, outline, w))
    c["base"] = c["surface"]
    c["mantle"] = to_hex(darken(surface, 0.03))
    c["crust"] = to_hex(darken(surface, 0.05))

    c.update(success="b5ccba", onSuccess="213528", successContainer="374b3e", onSuccessContainer="d1e9d6")
    return c


# --- Writers ---------------------------------------------------------------------------------

def write(path: Path, text: str) -> bool:
    """Atomic write; a symlink is replaced by a regular file (Zed ignores writes through one).
    False when the file already held `text`."""
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.is_symlink():
        path.unlink()
    elif path.exists() and path.read_text() == text:
        return False
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix="." + path.name)
    with os.fdopen(fd, "w") as f:
        f.write(text)
    os.replace(tmp, path)
    return True


def fill(c: dict[str, str], name: str, hash_: bool = True, **extra: str) -> str:
    """Caelestia template syntax: {{ $name }} -> colour; {{ name.hex }} etc. -> dynamic form."""
    text = (TEMPLATES / name).read_text()
    for k, v in extra.items():
        text = text.replace("{{ $" + k + " }}", v)
    text = re.sub(r"\{\{ \$(\w+) \}\}", lambda m: ("#" if hash_ else "") + c[m.group(1)] if m.group(1) in c else m.group(0), text)

    def dynamic(m: re.Match) -> str:
        parts = m.group(1).strip().split(".")
        if len(parts) != 2 or parts[0] not in c:
            return m.group(0)
        h = c[parts[0]]
        r, g, b = (int(h[i:i + 2], 16) for i in (0, 2, 4))
        forms = {"hex": h, "rgb": f"rgb({r},{g},{b})", "red": str(r), "green": str(g), "blue": str(b)}
        return forms.get(parts[1], m.group(0))
    text = re.sub(r"\{\{((?:(?!\{\{|\}\}).)*)\}\}", dynamic, text)
    return re.sub(r"\{\{\s*mode\s*\}\}", "dark", text)


def has(*things: str) -> bool:
    """An app counts as present when its command or its config/data folder exists."""
    for t in things:
        if "/" in t:
            if Path(t).expanduser().exists():
                return True
        elif shutil.which(t):
            return True
    return False


def signal(proc: str) -> None:
    subprocess.run(["pkill", "-USR2", "-x", proc], stderr=subprocess.DEVNULL)


def editor_ptys() -> set[str]:
    """Terminals inside editors that keep their own theme (VS Code and its forks set
    TERM_PROGRAM=vscode). The OSC colours would turn their background into ours."""
    ptys = set()
    for proc in Path("/proc").iterdir():
        if not proc.name.isdigit():
            continue
        try:
            tty = os.readlink(proc / "fd" / "0")
            if tty.startswith("/dev/pts/") and b"\0TERM_PROGRAM=vscode\0" in b"\0" + (proc / "environ").read_bytes():
                ptys.add(tty)
        except OSError:
            pass  # gone, or another user's
    return ptys


def terminal(c: dict[str, str]) -> None:
    def osc(hex_: str, *idx: int) -> str:
        return f"\x1b]{';'.join(map(str, idx))};rgb:{hex_[0:2]}/{hex_[2:4]}/{hex_[4:6]}\x1b\\"
    seq = osc(c["onSurface"], 10) + osc(c["surface"], 11) + osc(c["primary"], 12)
    seq += "".join(osc(c[f"term{i}"], 4, i) for i in range(16))
    # 16-18: primary, secondary, tertiary (the fish greeting and fastfetch print in these).
    seq += osc(c["primary"], 4, 16) + osc(c["secondary"], 4, 17) + osc(c["tertiary"], 4, 18)
    write(STATE / "sequences.txt", seq)
    if os.environ.get("LEDGE_THEME_NO_PTS") or gnome_active():  # tests; GNOME's terminals
        return
    skip = editor_ptys()
    for pt in Path("/dev/pts").iterdir():
        if not pt.name.isdigit() or str(pt) in skip:
            continue
        try:
            fd = os.open(pt, os.O_WRONLY | os.O_NONBLOCK | os.O_NOCTTY)
            try:
                os.write(fd, seq.encode())
            finally:
                os.close(fd)
        except OSError:
            pass  # another user's, closed, or busy


def hyprland(c: dict[str, str]) -> None:
    """Prints "hypr-changed" so ledge reloads Hyprland only when its colours changed."""
    if write(CONFIG / "hypr/scheme/current.lua",
          "-- Written by ledge (theme/apply.py) on each palette change.\nreturn {\n"
          + "".join(f'  {k} = "{v}",\n' for k, v in c.items()) + "}\n"):
        print("hypr-changed")


def cursor_prefs() -> tuple[str, int]:
    """Settings › Appearance › Cursor: (style, size) from ~/.config/ledge/settings.json."""
    try:
        a = json.loads((CONFIG / "ledge/settings.json").read_text()).get("appearance", {})
        return str(a.get("cursorStyle", "palette")), int(a.get("cursorSize", 24))
    except (OSError, ValueError):
        return "palette", 24


def cursor(c: dict[str, str], style: str | None = None, size: int | None = None) -> None:
    """Switch to the prebuilt cursor variant for the chosen style and this palette (theme/cursor).
    A variant not built yet is rendered by a detached, niced copy of this script (`--cursor`),
    which switches as soon as it exists. Open GTK / XWayland apps keep the old cursor."""
    sys.path.insert(0, str(Path(__file__).resolve().parent / "cursor"))
    import cursor as theme
    if style is None or size is None:
        style, size = cursor_prefs()
    if theme.apply(style, size, c["primary"]):
        return
    if shutil.which("hyprcursor-util") and shutil.which("rsvg-convert"):
        subprocess.Popen([sys.executable, "-I", __file__, "--cursor"],
                         start_new_session=True, stdin=subprocess.DEVNULL,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def build_cursors() -> int:
    """Render the wanted cursor variant and the rest of its style."""
    os.nice(10)
    sys.path.insert(0, str(Path(__file__).resolve().parent / "cursor"))
    import cursor as theme
    theme.build_all()
    return 0


def gnome_active() -> bool:
    """GNOME owns the live GTK files and dconf keys now (theme/session.py)."""
    try:
        return (STATE / "session-theme/active").read_text().strip() == "gnome"
    except OSError:
        return False


def apps(c: dict[str, str]) -> None:
    gnome = gnome_active()
    # In GNOME: into Hyprland's stored set, which its next login brings back.
    gtk = STATE / "session-theme/hyprland" if gnome else CONFIG
    for d in "gtk-3.0", "gtk-4.0":
        write(gtk / d / "gtk.css", fill(c, "gtk.css"))
        write(gtk / d / "thunar.css", fill(c, "thunar.css"))
    if shutil.which("dconf") and not gnome:
        subprocess.run(["dconf", "write", "/org/gnome/desktop/interface/color-scheme", "'prefer-dark'"])

    if has("~/.config/qtengine"):
        write(CONFIG / "qtengine/ledge.colors", fill(c, "qtdark.colors"))
        icons = subprocess.run(["dconf", "read", "/org/gnome/desktop/interface/icon-theme"],
                               capture_output=True, text=True).stdout.strip().strip("'") if shutil.which("dconf") else ""
        conf = fill(c, "qtengine.json", mode="Dark").replace("caelestia.colors", "ledge.colors")
        if icons:
            conf = conf.replace('"iconTheme": "Papirus-Dark"', f'"iconTheme": "{icons}"')
        write(CONFIG / "qtengine/config.json", conf)

    if has("btop"):
        write(CONFIG / "btop/themes/ledge.theme", fill(c, "btop.theme"))
        signal("btop")
    if has("htop"):
        write(CONFIG / "htop/htoprc", fill(c, "htop.theme"))
        signal("htop")
    if has("nvtop"):
        write(CONFIG / "nvtop/nvtop.colors", fill(c, "nvtop.colors"))
    if has("cava"):
        write(CONFIG / "cava/config", fill(c, "cava.conf"))
        signal("cava")
    if has("fuzzel"):
        write(CONFIG / "fuzzel/fuzzel.ini", fill(c, "fuzzel.ini", hash_=False))

    clients = [d for d in ("Equicord", "Vencord", "BetterDiscord", "equibop", "vesktop", "legcord")
               if (CONFIG / d).is_dir()]
    if clients and shutil.which("sass"):
        with tempfile.TemporaryDirectory() as tmp:
            Path(tmp, "_colours.scss").write_text("".join(f"${k}: #{v};\n" for k, v in c.items()))
            css = subprocess.run(["sass", "-I", tmp, str(TEMPLATES / "discord.scss")],
                                 capture_output=True, text=True).stdout
        if css:
            for d in clients:
                write(CONFIG / d / "themes/ledge.theme.css", css)

    if has("zed", "zeditor", "~/.config/zed"):
        write(CONFIG / "zed/themes/ledge.json", fill(c, "zed.json").replace('"Caelestia', '"ledge'))
    if has("spicetify"):
        write(CONFIG / "spicetify/Themes/ledge/color.ini",
              fill(c, "spicetify-dark.ini", hash_=False).replace("[caelestia]", "[ledge]"))
    if has("warp-terminal"):
        write(DATA / "warp-terminal/themes/ledge.yaml", fill(c, "warp.yaml", warp_mode="darker"))
    if has("~/.local/share/PandoraLauncher"):
        write(DATA / "PandoraLauncher/themes/ledge.json", fill(c, "pandora.json", mode="dark"))


def main() -> int:
    if sys.argv[1:] == ["--cursor"]:
        return build_cursors()
    # Settings › Appearance › Cursor changed: apply that style and size to the current palette.
    if len(sys.argv) == 5 and sys.argv[1] == "--cursor-pick":
        cursor({"primary": sys.argv[4]}, sys.argv[2], int(sys.argv[3]))
        return 0
    if len(sys.argv) != 2:
        print(__doc__.strip().splitlines()[2], file=sys.stderr)
        return 2
    arg = sys.argv[1]
    scheme = json.loads(arg if arg.lstrip().startswith("{") else Path(arg).read_text()).get("scheme") or {}
    if "primary" not in scheme or "surface" not in scheme:
        print("apply.py: no palette given", file=sys.stderr)
        return 1
    c = build(scheme)
    for step in terminal, hyprland, apps, cursor:
        try:
            step(c)
        except Exception as e:  # one broken app must not stop the others
            print(f"apply.py: {step.__name__}: {e}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
