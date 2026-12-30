"""Cursor themes in the palette's colours, built from Bibata Modern's SVGs (GPL-3.0, see LICENSE).

Settings › Appearance › Cursor picks a style (Prefs.appearance.cursorStyle):
  palette    dark fill, accent outline   } follow the palette: one variant per 15° of hue plus
  inverted   accent fill, dark outline   } grey, the one nearest the primary colour is used
  classic, ice, amber, graphite, rose, sky, mint, lavender: fixed colours
and a size (cursorSize, px).

Rendering a theme takes about a second of every core, too slow for each wallpaper change, so
variants are built once, lazily: the first time a style is picked its variants are rendered in
the background (the wanted one first) into ~/.local/share/icons/ledge-cursor-<style>[-<hue|grey>],
each with
  hyprcursors/   SVG cursors for Hyprland (hyprcursor, sharp at any size)
  cursors/       XCursor files for GTK, Qt and XWayland apps (rendered with rsvg-convert)
After that a palette change only picks a variant (select): the symlink
~/.local/share/icons/ledge-cursor (XCURSOR_THEME at login), hyprctl setcursor, gsettings and
Hyprland's XCURSOR_SIZE for apps it starts.

The colours replace Bibata's placeholders: #00FF00 = fill, #0000FF = outline, #FF0000 = the busy
spinner's disc. Palette variants use the dark Material tonal-spot scheme of their hue (surface and
primary), like matugen's palette for a wallpaper of that hue.
"""

import fcntl
import functools
import hashlib
import json
import os
import re
import shutil
import struct
import subprocess
import tempfile
import tomllib
from concurrent.futures import ThreadPoolExecutor
from io import BytesIO
from pathlib import Path

from materialyoucolor.dynamiccolor.material_dynamic_colors import MaterialDynamicColors
from materialyoucolor.hct import Hct
from materialyoucolor.scheme.scheme_tonal_spot import SchemeTonalSpot
from PIL import Image

HERE = Path(__file__).resolve().parent
SVG = HERE / "svg"
NAME = "ledge-cursor"
ICONS = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share")) / "icons"
LINK = ICONS / NAME
STATE = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state")) / "ledge"
# XCursor sizes; apps pick the nearest one to XCURSOR_SIZE.
SIZES = (24, 32, 48, 64)
# XCursor animations keep every n-th frame (each shown n times as long); Hyprland gets all.
FRAME_STEP = 2
# Bump when a change here alters the rendered themes, so existing variants are rebuilt.
VERSION = 3
CANVAS = 256  # Bibata's SVG canvas; hotspots in cursors.toml are in these units
HUE_STEP = 15
# Primary colours with less chroma than this get the grey variant.
GREY_CHROMA = 12
DEFAULT_STYLE = "palette"
DYNAMIC = ("palette", "inverted")
# Fixed styles: (fill, outline), the spinner disc takes the fill.
FIXED = {
    "classic": ("000000", "ffffff"), "ice": ("ffffff", "000000"), "amber": ("ff8300", "ffffff"),
    "graphite": ("2a2d33", "d5d9de"), "rose": ("f2a5b8", "1a1214"), "sky": ("8ab4ff", "0b1220"),
    "mint": ("a7d9a1", "0b120c"), "lavender": ("c8b6ff", "140f1f"),
}
STYLES = DYNAMIC + tuple(FIXED)


def hct(hex_: str) -> Hct:
    return Hct.from_int(int("0xFF" + hex_.lstrip("#"), 16))


@functools.cache
def tones() -> dict[str, tuple[str, str]]:
    """Hue key ("000".."345", "grey") -> (dark surface, primary) hex."""
    out = {"grey": ("131313", "c6c6c6")}
    for h in range(0, 360, HUE_STEP):
        s = SchemeTonalSpot(Hct.from_hct(h, 48, 50), True, 0.0)
        out[f"{h:03d}"] = tuple(f"{r.get_argb(s) & 0xFFFFFF:06x}"
                                for r in (MaterialDynamicColors.surface, MaterialDynamicColors.primary))
    return out


@functools.cache
def variants() -> dict[str, tuple[str, str, str]]:
    """Variant name -> (fill, outline, spinner) hex."""
    out = {}
    for key, (dark, primary) in tones().items():
        out[f"{NAME}-palette-{key}"] = (dark, primary, primary)
        out[f"{NAME}-inverted-{key}"] = (primary, dark, primary)
    for style, (fill, outline) in FIXED.items():
        out[f"{NAME}-{style}"] = (fill, outline, fill)
    return out


def style_of(name: str) -> str:
    return name.removeprefix(NAME + "-").split("-")[0]


def nearest(style: str, primary: str) -> str:
    """Variant of `style` for the palette whose primary colour is `primary`."""
    if style not in STYLES:
        style = DEFAULT_STYLE
    if style in FIXED:
        return f"{NAME}-{style}"
    c = hct(primary)
    if c.chroma < GREY_CHROMA:
        return f"{NAME}-{style}-grey"
    def gap(item):
        h = hct(item[1][1]).hue
        return min(abs(h - c.hue), 360 - abs(h - c.hue))
    key = min(((k, v) for k, v in tones().items() if k != "grey"), key=gap)[0]
    return f"{NAME}-{style}-{key}"


def stamp(name: str) -> str:
    return hashlib.sha1(f"{VERSION}{variants()[name]}{SIZES}{FRAME_STEP}".encode()).hexdigest()


def ready(name: str) -> bool:
    f = ICONS / name / ".stamp"
    return f.exists() and f.read_text() == stamp(name)


def shapes() -> list[dict]:
    """[{name, aliases, files (frame SVGs, in order), hot (x, y), delay}] from cursors.toml."""
    conf = tomllib.loads((HERE / "cursors.toml").read_text())["cursors"]
    fallback = conf.pop("fallback_settings")
    out = []
    for key, c in conf.items():
        pattern = c["png"].removesuffix(".png")
        if "*" in pattern:
            stem = pattern.removesuffix("-*")
            files = sorted((SVG / stem).glob(stem + "-*.svg"))
        else:
            files = [SVG / (pattern + ".svg")]
        if not files or not all(f.exists() for f in files):
            continue
        out.append({
            "name": c.get("x11_name", key),
            "aliases": [a for a in c.get("x11_symlinks", []) if a != c.get("x11_name", key)],
            "files": files,
            "hot": (c.get("x_hotspot", fallback["x_hotspot"]), c.get("y_hotspot", fallback["y_hotspot"])),
            "delay": c.get("x11_delay", fallback["x11_delay"]),
        })
    return out


def luminance(hex_: str) -> float:
    def lin(c: float) -> float:
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (lin(int(hex_[i:i + 2], 16) / 255) for i in (0, 2, 4))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a: str, b: str) -> float:
    la, lb = sorted((luminance(a), luminance(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def recolour(text: str, fill: str, outline: str, accent: str) -> str:
    """Replace every colour in a Bibata SVG. Besides the placeholders, Bibata hardcodes colours of
    its own: a tint per resize corner (yellow, orange, blue, green), the busy spinner's four
    petals, the badge discs of copy / link / pin / context-menu / ... and the red no-drop disc.
    Those all take the accent; the white glyphs on the badges and the petals take whichever of
    fill and outline stands out on it. X_cursor and wayland-cursor are plain black and white:
    black = fill, white = outline."""
    mark = fill if contrast(fill, accent) >= contrast(outline, accent) else outline
    fallback = '"black"' in text
    fixed = {"#00FF00": fill, "#0000FF": outline, "#FF0000": accent,
             "BLACK": fill, "WHITE": outline if fallback else mark,
             # spinner petals, drawn over the accent disc
             "#F05024": mark, "#FCB813": mark, "#7EBA41": mark, "#32A0DA": mark}

    def swap(m: re.Match) -> str:
        return f'{m[1]}="#{fixed.get(m[2].upper(), accent)}"'
    return re.sub(r'\b(fill|stroke|stop-color|flood-color)="(#[0-9A-Fa-f]{6}|white|black)"', swap, text)


def hyprcursor(name: str, src: Path, items: list[dict], tmp: Path) -> Path:
    """Source tree for hyprcursor-util, packed into tmp/theme_<NAME>."""
    root = tmp / "hypr"
    (root / "hyprcursors").mkdir(parents=True)
    (root / "manifest.hl").write_text(
        f"name = {name}\ndescription = Bibata Modern in ledge's colours\nversion = 1\ncursors_directory = hyprcursors\n")
    for s in items:
        d = root / "hyprcursors" / s["name"]
        d.mkdir()
        lines = ["resize_algorithm = bilinear",
                 f"hotspot_x = {s['hot'][0] / CANVAS:.4f}",
                 f"hotspot_y = {s['hot'][1] / CANVAS:.4f}"]
        lines += [f"define_override = {a}" for a in s["aliases"]]
        for f in s["files"]:
            shutil.copy(src / f.name, d / f.name)
            lines.append(f"define_size = 0, {f.name}" + (f", {s['delay']}" if len(s["files"]) > 1 else ""))
        (d / "meta.hl").write_text("\n".join(lines) + "\n")
    out = tmp / "packed"
    out.mkdir()  # hyprcursor-util does not create it
    subprocess.run(["hyprcursor-util", "--create", str(root), "--output", str(out)],
                   check=True, capture_output=True)
    return out / f"theme_{name}"


def xcursor_file(frames: list[list[Image.Image]], hot: tuple[int, int], delay: int) -> bytes:
    """XCursor binary: frames[size_index][frame] images, all sizes in one file."""
    chunks = []
    for per_size in frames:
        for img in per_size:
            w, h = img.size
            # "BGRa" = premultiplied B, G, R, A bytes: XCursor's little-endian ARGB words.
            px = img.tobytes("raw", "BGRa")
            xh, yh = round(hot[0] * w / CANVAS), round(hot[1] * h / CANVAS)
            chunks.append((w, struct.pack("<9I", 36, 0xFFFD0002, w, 1, w, h, min(xh, w - 1), min(yh, h - 1), delay) + px))
    head = 16 + 12 * len(chunks)
    toc, body, pos = b"", b"", head
    for size, data in chunks:
        toc += struct.pack("<3I", 0xFFFD0002, size, pos)
        body += data
        pos += len(data)
    return b"Xcur" + struct.pack("<3I", 16, 0x10000, len(chunks)) + toc + body


def render(svg: Path) -> list[Image.Image]:
    """One rsvg-convert run at the largest size; the smaller ones are scaled down from it."""
    png = subprocess.run(["rsvg-convert", "-w", str(SIZES[-1]), "-h", str(SIZES[-1]), str(svg)],
                         check=True, capture_output=True).stdout
    big = Image.open(BytesIO(png)).convert("RGBA")
    return [big if n == SIZES[-1] else big.resize((n, n), Image.LANCZOS) for n in SIZES]


def build(name: str) -> bool:
    """Render variant `name` unless it is up to date. True when it built it."""
    fill, outline, spin = variants()[name]
    ICONS.mkdir(parents=True, exist_ok=True)
    # One builder at a time (palette changes can start several).
    with open(ICONS / f".{NAME}.lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if ready(name):
            return False
        items = shapes()
        with tempfile.TemporaryDirectory() as t:
            tmp = Path(t)
            src = tmp / "svg"
            src.mkdir()
            for s in items:
                for f in s["files"]:
                    (src / f.name).write_text(recolour(f.read_text(), fill, outline, spin))

            packed = hyprcursor(name, src, items, tmp)

            xdir = tmp / "cursors"
            xdir.mkdir()
            with ThreadPoolExecutor(max(1, (os.cpu_count() or 4) // 2)) as pool:
                keep = {s["name"]: s["files"][::FRAME_STEP] if len(s["files"]) > 1 else s["files"] for s in items}
                jobs = {(n, i): pool.submit(render, src / f.name) for n, fs in keep.items() for i, f in enumerate(fs)}
                for s in items:
                    n = len(keep[s["name"]])
                    imgs = [jobs[(s["name"], i)].result() for i in range(n)]
                    frames = [[im[k] for im in imgs] for k in range(len(SIZES))]
                    delay = s["delay"] * (FRAME_STEP if n > 1 else 1)
                    (xdir / s["name"]).write_bytes(xcursor_file(frames, s["hot"], delay))
                    for a in s["aliases"]:
                        if not (xdir / a).exists():
                            (xdir / a).symlink_to(s["name"])

            new = tmp / "theme"
            new.mkdir()
            shutil.move(str(packed / "hyprcursors"), new / "hyprcursors")
            shutil.copy(packed / "manifest.hlc" if (packed / "manifest.hlc").exists() else packed / "manifest.hl", new)
            shutil.move(str(xdir), new / "cursors")
            (new / "index.theme").write_text(f"[Icon Theme]\nName={name}\nComment=Bibata Modern in ledge's colours\n")
            (new / "cursor.theme").write_text(f"[Icon Theme]\nInherits={name}\n")
            (new / ".stamp").write_text(stamp(name))
            out = ICONS / name
            shutil.rmtree(out, ignore_errors=True)
            shutil.copytree(new, out, symlinks=True)
    return True


def select(name: str, size: int) -> None:
    """Point ledge-cursor at `name` and switch Hyprland, GTK and new apps to it and `size`."""
    if not (LINK.is_symlink() and os.readlink(LINK) == name):
        if LINK.exists() and not LINK.is_symlink():
            shutil.rmtree(LINK)  # the single theme earlier versions wrote here
        tmp = LINK.with_name(NAME + ".new")
        tmp.unlink(missing_ok=True)
        tmp.symlink_to(name)
        tmp.rename(LINK)
    # Every time, not only on a change: after a login Hyprland starts from its own config.
    run = lambda *cmd: subprocess.run(cmd, capture_output=True)
    run("hyprctl", "setcursor", name, str(size))
    run("hyprctl", "eval", f'hl.env("XCURSOR_SIZE", "{size}")')
    try:
        gnome = (STATE / "session-theme/active").read_text().strip() == "gnome"
    except OSError:
        gnome = False
    if shutil.which("gsettings") and not gnome:  # GNOME has its own cursor (theme/session.py)
        run("gsettings", "set", "org.gnome.desktop.interface", "cursor-theme", name)
        run("gsettings", "set", "org.gnome.desktop.interface", "cursor-size", str(size))


def wanted() -> tuple[str, int]:
    """(variant, size) last asked for; ("", 24) when none."""
    try:
        w = json.loads((STATE / "cursor-wanted.json").read_text())
        return w["name"], int(w["size"])
    except (OSError, ValueError, KeyError):
        return "", 24


def apply(style: str, size: int, primary: str) -> bool:
    """Select the variant for `style` and the palette's `primary`. False when it is not built yet:
    then run build_all (apply.py --cursor) to render it and switch."""
    name = nearest(style, primary)
    STATE.mkdir(parents=True, exist_ok=True)
    (STATE / "cursor-wanted.json").write_text(json.dumps({"name": name, "size": size}) + "\n")
    if not ready(name):
        return False
    select(name, size)
    return True


def build_all() -> None:
    """Build the wanted variant and select it, then the rest of its style (palette changes then
    switch instantly). Variants of other versions are removed."""
    first, _ = wanted()
    if first not in variants():
        return
    same = [n for n in variants() if style_of(n) == style_of(first) and n != first]
    for name in [first] + same:
        build(name)
        # The choice may have changed meanwhile: switch as soon as its variant exists.
        w, size = wanted()
        if w and ready(w):
            select(w, size)
        if style_of(w) != style_of(first):
            return  # another style was picked; its own builder renders it
    for d in ICONS.glob(NAME + "-*"):
        if d.is_dir() and not d.is_symlink() and d.name not in variants():
            shutil.rmtree(d, ignore_errors=True)
