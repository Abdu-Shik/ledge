#!/usr/bin/env python3
"""Seed colour for a wallpaper with no colour of its own.

    theme/grey_seed.py <image>

matugen falls back to its default blue (#4285f4) when an image has no usable colour, as with
black-and-white art. services/Colors.qml then asks this script for a seed and runs matugen again
with `--fallback-color <seed> -t scheme-neutral`, so the palette is a grey leaning the way the
image leans (warm or cool) instead of blue.

The lean is the hue of the mean colour of the image's non-dark pixels. The seed keeps that hue
at a fixed low saturation; an image too neutral to have a lean gets a warm grey. Prints "#rrggbb".
"""

import colorsys
import sys

WARM_HUE = 27 / 360       # default lean: warm grey, like paper and ink
SEED_SAT = 0.07           # HSL saturation of the seed: enough for matugen to keep the hue
SEED_LIGHT = 0.51
MIN_CHROMA = 1.5 / 255    # mean-colour spread below this is noise, not a lean
MIN_LUMA = 0.25           # ignore near-black pixels: their tint is mostly compression noise


def lean_hue(path: str) -> float:
    from PIL import Image

    with Image.open(path) as im:
        im.draft("RGB", (512, 512))
        im = im.convert("RGB")
        im.thumbnail((256, 256))
        data = im.tobytes()
    px = [tuple(data[i:i + 3]) for i in range(0, len(data), 3)]
    bright = [p for p in px if (0.299 * p[0] + 0.587 * p[1] + 0.114 * p[2]) / 255 > MIN_LUMA]
    sample = bright or px
    r, g, b = (sum(p[i] for p in sample) / len(sample) / 255 for i in range(3))
    if max(r, g, b) - min(r, g, b) < MIN_CHROMA:
        return WARM_HUE
    return colorsys.rgb_to_hls(r, g, b)[0]


def main() -> None:
    try:
        hue = lean_hue(sys.argv[1])
    except Exception:
        hue = WARM_HUE
    r, g, b = colorsys.hls_to_rgb(hue, SEED_LIGHT, SEED_SAT)
    print("#" + "".join(f"{round(v * 255):02x}" for v in (r, g, b)))


if __name__ == "__main__":
    main()
