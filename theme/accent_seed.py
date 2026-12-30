#!/usr/bin/env python3
"""The colour that best represents a wallpaper, as a target for matugen's source colour.

    theme/accent_seed.py <image>

matugen offers up to four source colours per image but can only pick by a single property: the most
common one may be a dull background, the most saturated one a tiny detail. This weighs both: every
clearly tinted pixel votes for its hue with its chroma, and near-grey ones do not vote, so a large
area wins over a small one unless the large one is dull or the small one much more vivid. services/Colors.qml passes the result to matugen with
`--prefer closest-to-fallback`, which takes the nearest of its own candidates.

Prints "#rrggbb", or nothing for an image with too little colour to judge.
"""

import colorsys
import sys

MIN_CHROMA = 30           # max - min channel (0-255); below this a pixel counts as grey. Lower lets
                          # pale skies and slate backgrounds outvote the real accent
MIN_SHARE = 0.005         # tinted share of the image below which there is no answer
BINS = 36                 # hue bins of 10 degrees
SPREAD = 2                # a hue also counts its neighbours this many bins away


def accent(path: str) -> str:
    from PIL import Image

    with Image.open(path) as im:
        im.draft("RGB", (512, 512))
        im = im.convert("RGB")
        im.thumbnail((192, 192))
        data = im.tobytes()
    bins = [[0.0, 0.0, 0.0, 0.0] for _ in range(BINS)]   # weight, weighted r, g, b
    tinted = 0
    for i in range(0, len(data), 3):
        r, g, b = data[i:i + 3]
        chroma = max(r, g, b) - min(r, g, b)
        if chroma < MIN_CHROMA:
            continue
        tinted += 1
        e = bins[int(colorsys.rgb_to_hsv(r, g, b)[0] * BINS) % BINS]
        for k, v in enumerate((chroma, chroma * r, chroma * g, chroma * b)):
            e[k] += v
    if tinted < MIN_SHARE * len(data) / 3:
        return ""

    def around(n: int) -> list:
        near = [bins[(n + d) % BINS] for d in range(-SPREAD, SPREAD + 1)]
        return [sum(e[k] for e in near) for k in range(4)]

    w, r, g, b = max((around(n) for n in range(BINS)), key=lambda e: e[0])
    return "#" + "".join(f"{round(v / w):02x}" for v in (r, g, b))


def main() -> None:
    try:
        print(accent(sys.argv[1]))
    except Exception as e:
        print(f"accent_seed: {e}", file=sys.stderr)


if __name__ == "__main__":
    main()
