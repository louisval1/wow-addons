"""Builds the chip textures from the Codex art in ART_SRC (default art-source).

    python3 tools/chips.py
"""
import os

import numpy as np
from PIL import Image

SRC = os.environ.get("ART_SRC", os.path.join(os.path.dirname(__file__), "..", "art-source"))
DST = os.path.join(os.path.dirname(__file__), "..", "Media")

JOBS = [  # source, texture, size
    ("chip_stack", "chip_stack", 128),
    ("chip_pile", "chip_pile", 256),
]

for src, dst, size in JOBS:
    im = Image.open(os.path.join(SRC, src + ".png")).convert("RGBA")
    a = np.array(im)
    alpha = a[..., 3]
    alpha[alpha >= 245] = 255          # the art is about 253 opaque: make it solid
    alpha[alpha <= 8] = 0
    im = Image.fromarray(a)
    im = im.crop(im.getbbox())
    side = max(im.size)
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(im, ((side - im.width) // 2, (side - im.height) // 2))
    sq = sq.resize((size, size), Image.LANCZOS)
    sq.save(os.path.join(DST, dst + ".tga"))
    print("wrote", dst, size)
