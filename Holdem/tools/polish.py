"""Builds the 1.6 polish textures (seat plates, tags, dealer button, rings,
title, tavern buttons, UI icons, minimap icon, winner banner, turn glow)
from the Codex art in ART_SRC (default art-source).

    python3 tools/polish.py
"""
import os

import numpy as np
from PIL import Image

SRC = os.environ.get("ART_SRC", os.path.join(os.path.dirname(__file__), "..", "art-source"))
MEDIA = os.path.join(os.path.dirname(__file__), "..", "Media")


def load(name, trim=True):
    im = Image.open(os.path.join(SRC, name + ".png")).convert("RGBA")
    a = np.array(im)
    al = a[..., 3]
    al[al < 20] = 0
    al[al >= 245] = 255
    im = Image.fromarray(a)
    return im.crop(im.getbbox()) if trim else im


def save(im, path, size):
    im = im.resize(size, Image.LANCZOS)
    im.save(os.path.join(MEDIA, path))
    print("wrote", path, size)


def square(im):
    side = max(im.size)
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(im, ((side - im.width) // 2, (side - im.height) // 2))
    return sq


def grid(name, out, cols=4, rows=2, cell=128, alpha_min=40):
    sheet = load(name, trim=False)
    a = np.array(sheet)
    a[..., 3][a[..., 3] < alpha_min] = 0
    sheet = Image.fromarray(a)
    cw, ch = sheet.width / cols, sheet.height / rows
    atlas = Image.new("RGBA", (cols * cell, rows * cell), (0, 0, 0, 0))
    pad = cell // 32
    for r in range(rows):
        for c in range(cols):
            piece = sheet.crop((int(c * cw), int(r * ch), int((c + 1) * cw), int((r + 1) * ch)))
            box = piece.getbbox()
            if not box:
                continue
            piece = square(piece.crop(box)).resize((cell - 2 * pad, cell - 2 * pad), Image.LANCZOS)
            atlas.paste(piece, (c * cell + pad, r * cell + pad))
    atlas.save(os.path.join(MEDIA, out))
    print("wrote", out, atlas.size)


save(load("seat_plate"), "plate.tga", (512, 128))
save(load("seat_tag"), "tag.tga", (512, 64))
save(square(load("dealer_button")), "dealer.tga", (128, 128))
save(square(load("lobby_b_ring")), "ring.tga", (256, 256))
save(load("title_plaque"), "title.tga", (1024, 128))
save(load("winner_banner"), "banner.tga", (1024, 256))
save(square(load("minimap_icon")), "minimap.tga", (64, 64))
save(load("turn_glow", trim=False), "glow.tga", (256, 256))
grid("ui_icons", os.path.join("lobby", "uiicons.tga"))

# Tavern buttons: four plaques stacked vertically -> btn_<colour>.tga
tav = load("tavern_buttons")
a = np.array(tav)[..., 3]
rows = np.where(a.max(axis=1) > 40)[0]
# split into the four bands of opaque rows
bands, start = [], rows[0]
for prev, cur in zip(rows, rows[1:]):
    if cur - prev > 4:
        bands.append((start, prev))
        start = cur
bands.append((start, rows[-1]))
assert len(bands) == 4, bands
for (y0, y1), colour in zip(bands, ("red", "green", "orange", "gray")):
    piece = tav.crop((0, y0, tav.width, y1 + 1))
    piece = piece.crop(piece.getbbox())
    save(piece, f"btn_{colour}.tga", (512, 128))
