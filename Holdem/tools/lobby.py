"""Builds the lobby textures (Royal card room, concept B) from the Codex art.

    python3 tools/lobby.py       # ART_SRC defaults to art-source
"""
import os

import numpy as np
from PIL import Image

SRC = os.environ.get("ART_SRC", os.path.join(os.path.dirname(__file__), "..", "art-source"))
DST = os.path.join(os.path.dirname(__file__), "..", "Media", "lobby")
os.makedirs(DST, exist_ok=True)


def load(name):
    return Image.open(os.path.join(SRC, name + ".png")).convert("RGBA")


def clean(im, lo=24):
    a = np.array(im)
    al = a[..., 3]
    al[al < lo] = 0
    al[al >= 245] = 255
    return Image.fromarray(a)


def save(im, name):
    im.save(os.path.join(DST, name + ".tga"))
    print("wrote", name, im.size)


# Background: shown at 880x640, stored 2048x1024 (stretched back by the UI).
save(load("lobby_bg_alliance").resize((2048, 1024), Image.LANCZOS), "bg")

# Icons: 4 x 2 sheet -> 512x256 atlas of 128px cells, each trimmed and centred.
sheet = clean(load("lobby_b_icons"), 40)
cw, ch = sheet.width / 4, sheet.height / 2
atlas = Image.new("RGBA", (512, 256), (0, 0, 0, 0))
for r in range(2):
    for c in range(4):
        cell = sheet.crop((int(c * cw), int(r * ch), int((c + 1) * cw), int((r + 1) * ch)))
        cell = cell.crop(cell.getbbox())
        side = max(cell.size)
        sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
        sq.paste(cell, ((side - cell.width) // 2, (side - cell.height) // 2))
        atlas.paste(sq.resize((120, 120), Image.LANCZOS), (c * 128 + 4, r * 128 + 4))
save(atlas, "icons")

for src, dst, size in (("lobby_b_button", "button", (512, 128)), ("lobby_b_input", "input", (256, 128)),
                       ("lobby_b_ring", "ring", (128, 128)), ("lobby_b_row", "divider", (1024, 64))):
    im = clean(load(src))
    im = im.crop(im.getbbox())
    save(im.resize(size, Image.LANCZOS), dst)
