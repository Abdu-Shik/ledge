"""Cursor themes in the palette's colours, built from Bibata Modern's SVGs (GPL-3.0, see LICENSE).

Rendering a theme takes about a second of every core, too slow for each wallpaper change. So a
fixed set of variants is built once (one per 15° of hue, plus grey) into
~/.local/share/icons/ledge-cursor-<hue|grey>, each with
  hyprcursors/   SVG cursors for Hyprland (hyprcursor, sharp at any size)
  cursors/       XCursor files for GTK, Qt and XWayland apps (rendered with rsvg-convert)
and a palette change only picks the variant nearest its primary colour (select): a symlink
~/.local/share/icons/ledge-cursor (XCURSOR_THEME), hyprctl setcursor and gsettings.

The colours replace Bibata's placeholders: #00FF00 = fill, #0000FF = outline, #FF0000 = the busy
spinner's accent. Each variant uses the dark Material tonal-spot scheme of its hue: surface fill,
primary outline, like matugen's palette for a wallpaper of that hue.
"""

import fcntl
import functools
import hashlib
import os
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
SIZES = (24, 32, 48)
# XCursor animations keep every n-th frame (each shown n times as long); Hyprland gets all.
FRAME_STEP = 2
# Bump when a change here alters the rendered themes, so existing variants are rebuilt.
VERSION = 1
CANVAS = 256  # Bibata's SVG canvas; hotspots in cursors.toml are in these units
HUE_STEP = 15
# Primary colours with less chroma than this get the grey variant.
GREY_CHROMA = 12


def hct(hex_: str) -> Hct:
    return Hct.from_int(int("0xFF" + hex_.lstrip("#"), 16))


@functools.cache
def variants() -> dict[str, tuple[str, str]]:
    """Variant name -> (fill, outline) hex."""
    out = {f"{NAME}-grey": ("131313", "c6c6c6")}
    for h in range(0, 360, HUE_STEP):
        s = SchemeTonalSpot(Hct.from_hct(h, 48, 50), True, 0.0)
        out[f"{NAME}-{h:03d}"] = tuple(f"{r.get_argb(s) & 0xFFFFFF:06x}"
                                       for r in (MaterialDynamicColors.surface, MaterialDynamicColors.primary))
    return out


def nearest(primary: str) -> str:
    """Variant whose primary (outline) hue is closest to `primary`'s; grey when it has little colour."""
    c = hct(primary)
    if c.chroma < GREY_CHROMA:
        return f"{NAME}-grey"
    def gap(item):
        h = hct(item[1][1]).hue
        return min(abs(h - c.hue), 360 - abs(h - c.hue))
    return min((i for i in variants().items() if not i[0].endswith("grey")), key=gap)[0]


def stamp(name: str) -> str:
    fill, outline = variants()[name]
    return hashlib.sha1(f"{VERSION}{fill}{outline}{SIZES}{FRAME_STEP}".encode()).hexdigest()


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


def recolour(text: str, fill: str, outline: str, accent: str) -> str:
    for match, new in ("#00FF00", fill), ("#0000FF", outline), ("#FF0000", accent):
        text = text.replace(match, "#" + new).replace(match.lower(), "#" + new)
    return text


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
    fill, outline = variants()[name]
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
                    (src / f.name).write_text(recolour(f.read_text(), fill, outline, outline))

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


def select(name: str, size: str) -> None:
    """Point ledge-cursor at `name` and switch Hyprland and GTK to it. No-op if already there."""
    if LINK.is_symlink() and os.readlink(LINK) == name:
        return
    if LINK.exists() and not LINK.is_symlink():
        shutil.rmtree(LINK)  # the single theme earlier versions wrote here
    tmp = LINK.with_name(NAME + ".new")
    tmp.unlink(missing_ok=True)
    tmp.symlink_to(name)
    tmp.rename(LINK)
    subprocess.run(["hyprctl", "setcursor", name, size], capture_output=True)
    if shutil.which("gsettings"):
        subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "cursor-theme", name],
                       capture_output=True)


def wanted() -> str:
    try:
        return (STATE / "cursor-wanted").read_text().strip()
    except OSError:
        return ""


def apply(primary: str, size: str) -> bool:
    """Select the variant for `primary`. False when it is not built yet (run build_all)."""
    name = nearest(primary)
    STATE.mkdir(parents=True, exist_ok=True)
    (STATE / "cursor-wanted").write_text(name + "\n")
    if not ready(name):
        return False
    select(name, size)
    return True


def build_all(size: str) -> None:
    """Build the wanted variant first and select it, then every other one."""
    first = wanted()
    order = ([first] if first in variants() else []) + [n for n in variants() if n != first]
    for name in order:
        build(name)
        # The palette may have changed meanwhile: switch as soon as its variant exists.
        w = wanted()
        if w and ready(w):
            select(w, size)
