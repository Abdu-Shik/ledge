"""Cursor theme in the palette's colours, built from Bibata Modern's SVGs (GPL-3.0, see LICENSE).

build(fill, outline, accent) writes ~/.local/share/icons/ledge-cursor with
  hyprcursors/   SVG cursors for Hyprland (hyprcursor, sharp at any size)
  cursors/       XCursor files for GTK, Qt and XWayland apps (rendered with rsvg-convert)
and returns True when it changed anything. The colours replace Bibata's placeholders:
#00FF00 = fill, #0000FF = outline, #FF0000 = the busy spinner's accent.
"""

import hashlib
import os
import shutil
import struct
import subprocess
import tempfile
import tomllib
from io import BytesIO
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
SVG = HERE / "svg"
NAME = "ledge-cursor"
DATA = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
OUT = DATA / "icons" / NAME
# XCursor sizes; apps pick the nearest one to XCURSOR_SIZE.
SIZES = (24, 32, 48, 64)
CANVAS = 256  # Bibata's SVG canvas; hotspots in cursors.toml are in these units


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


def hyprcursor(src: Path, items: list[dict], tmp: Path) -> Path:
    """Source tree for hyprcursor-util, packed into tmp/theme_<NAME>."""
    root = tmp / "hypr"
    (root / "hyprcursors").mkdir(parents=True)
    (root / "manifest.hl").write_text(
        f"name = {NAME}\ndescription = Bibata Modern in ledge's colours\nversion = 1\ncursors_directory = hyprcursors\n")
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
    return out / f"theme_{NAME}"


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


def build(fill: str, outline: str, accent: str) -> bool:
    items = shapes()
    stamp = hashlib.sha1(f"{fill}{outline}{accent}{SIZES}".encode()
                         + (HERE / "cursor.py").read_bytes()).hexdigest()
    if (OUT / ".stamp").exists() and (OUT / ".stamp").read_text() == stamp:
        return False

    with tempfile.TemporaryDirectory() as t:
        tmp = Path(t)
        src = tmp / "svg"
        src.mkdir()
        for s in items:
            for f in s["files"]:
                (src / f.name).write_text(recolour(f.read_text(), fill, outline, accent))

        packed = hyprcursor(src, items, tmp)

        xdir = tmp / "cursors"
        xdir.mkdir()
        with ThreadPoolExecutor(max(1, (os.cpu_count() or 4) // 2)) as pool:
            jobs = {(s["name"], i): pool.submit(render, src / f.name)
                    for s in items for i, f in enumerate(s["files"])}
            for s in items:
                imgs = [jobs[(s["name"], i)].result() for i in range(len(s["files"]))]
                frames = [[im[k] for im in imgs] for k in range(len(SIZES))]
                (xdir / s["name"]).write_bytes(xcursor_file(frames, s["hot"], s["delay"]))
                for a in s["aliases"]:
                    if not (xdir / a).exists():
                        (xdir / a).symlink_to(s["name"])

        # Swap in the new theme in one step so a reading app never sees half of it.
        new = tmp / "theme"
        new.mkdir()
        shutil.move(str(packed / "hyprcursors"), new / "hyprcursors")
        shutil.copy(packed / "manifest.hlc" if (packed / "manifest.hlc").exists() else packed / "manifest.hl", new)
        shutil.move(str(xdir), new / "cursors")
        (new / "index.theme").write_text(f"[Icon Theme]\nName={NAME}\nComment=Bibata Modern in ledge's colours\n")
        (new / "cursor.theme").write_text(f"[Icon Theme]\nInherits={NAME}\n")
        (new / ".stamp").write_text(stamp)
        OUT.parent.mkdir(parents=True, exist_ok=True)
        old = OUT.with_name(NAME + ".old")
        shutil.rmtree(old, ignore_errors=True)
        if OUT.exists():
            OUT.rename(old)
        shutil.copytree(new, OUT, symlinks=True)
        shutil.rmtree(old, ignore_errors=True)
    return True
