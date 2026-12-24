"""Builds the side panel, pull-tab, checkbox, slider and emote textures from
the Codex art in ART_SRC (default art-source). The art is painted on black
with near-black navy insides, so the background is cut by flood-filling
from the image edge instead of by a brightness threshold.

    python3 tools/panel.py && python3 tools/blp.py Media/panel
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SRC = os.environ.get("ART_SRC", os.path.join(os.path.dirname(__file__), "..", "art-source"))
OUT = os.path.join(os.path.dirname(__file__), "..", "Media", "panel")
os.makedirs(OUT, exist_ok=True)


def cut(im, thresh=30):
    """RGBA copy of im with the black connected to the border made clear."""
    rgb = np.array(im.convert("RGB")).astype(np.int16)
    dark = rgb.max(axis=2) < thresh
    # a dark one-pixel border joins every outside region, then one fill
    mask = Image.fromarray(np.pad(np.where(dark, 0, 255).astype(np.uint8), 1)).copy()
    ImageDraw.floodfill(mask, (0, 0), 128)
    outside = np.array(mask)[1:-1, 1:-1] == 128
    alpha = Image.fromarray(np.where(outside, 0, 255).astype(np.uint8))
    alpha = alpha.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.8))
    out = im.convert("RGBA")
    out.putalpha(alpha)
    return out


def save(im, name, size):
    im = im.crop(im.getbbox()).resize(size, Image.LANCZOS)
    im.save(os.path.join(OUT, name + ".tga"))
    print("wrote", name, size)


def load(name):
    return Image.open(os.path.join(SRC, name + ".png"))


save(cut(load("panel_frame")), "frame", (512, 1024))
save(cut(load("panel_tab")), "tab", (128, 512))

def bolder(im, grow=11):
    """Thickens the gold line work so it still reads at 26 px on screen."""
    a = np.array(im).astype(np.int16)
    r, g, bl = a[..., 0], a[..., 1], a[..., 2]
    gold = (r > 120) & (g > 70) & (r - bl > 60) & (a[..., 3] > 200)
    mask = Image.fromarray((gold * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(grow))
    mask = mask.filter(ImageFilter.GaussianBlur(1.2))
    under = Image.new("RGBA", im.size, (214, 160, 52, 255))
    shade = Image.new("RGBA", im.size, (120, 78, 20, 255))
    under = Image.composite(under, shade, mask.filter(ImageFilter.MinFilter(5)))
    under.putalpha(mask)
    out = im.copy()
    out.alpha_composite(under)
    out.alpha_composite(im.copy().filter(ImageFilter.MaxFilter(3)) if False else Image.composite(im, Image.new("RGBA", im.size, (0, 0, 0, 0)), Image.fromarray((gold * 255).astype(np.uint8))))
    return out


box = load("checkbox")
atlas = Image.new("RGBA", (256, 128), (0, 0, 0, 0))
for i in range(2):
    half = cut(box.crop((i * box.width // 2, 0, (i + 1) * box.width // 2, box.height)))
    half = bolder(half.crop(half.getbbox()))
    atlas.paste(half.resize((128, 128), Image.LANCZOS), (i * 128, 0))
atlas.save(os.path.join(OUT, "checkbox.tga"))
print("wrote checkbox", atlas.size)

sl = load("slider")
save(cut(sl.crop((0, 0, sl.width // 2, sl.height))), "slider_track", (256, 32))
save(cut(sl.crop((sl.width // 2, 0, sl.width, sl.height))), "slider_knob", (64, 64))

em = load("emotes")
cell = 128
atlas = Image.new("RGBA", (4 * cell, 2 * cell), (0, 0, 0, 0))
for r in range(2):
    for c in range(4):
        piece = cut(em.crop((c * em.width // 4, r * em.height // 2, (c + 1) * em.width // 4, (r + 1) * em.height // 2)))
        piece = piece.crop(piece.getbbox())
        side = max(piece.size)
        sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
        sq.paste(piece, ((side - piece.width) // 2, (side - piece.height) // 2))
        atlas.paste(sq.resize((cell - 4, cell - 4), Image.LANCZOS), (c * cell + 2, r * cell + 2))
atlas.save(os.path.join(OUT, "emotes.tga"))
print("wrote emotes", atlas.size)

# Emotes for 1.6.9 (Codex emotes2.png): 8 x 4 cells. Rows 1-2 are sixteen
# reactions, row 3 eight things to throw, row 4 how each of them lands.
if os.path.exists(os.path.join(SRC, "emotes2.png")):
    em = Image.open(os.path.join(SRC, "emotes2.png"))
    clear = em.mode == "RGBA" and em.getchannel("A").getextrema()[0] < 16
    cell, cols, rows = 128, 8, 4
    atlas = Image.new("RGBA", (cols * cell, rows * cell), (0, 0, 0, 0))
    for r in range(rows):
        for c in range(cols):
            piece = em.crop((c * em.width // cols, r * em.height // rows, (c + 1) * em.width // cols, (r + 1) * em.height // rows))
            piece = piece.convert("RGBA") if clear else cut(piece)
            box = piece.getchannel("A").point(lambda a: 255 if a > 24 else 0).getbbox()
            if not box:
                continue
            piece = piece.crop(box)
            side = max(piece.size)
            sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
            sq.paste(piece, ((side - piece.width) // 2, (side - piece.height) // 2))
            atlas.paste(sq.resize((cell - 6, cell - 6), Image.LANCZOS), (c * cell + 3, r * cell + 3))
    atlas.save(os.path.join(OUT, "emotes2.tga"))
    print("wrote emotes2", atlas.size)

# Animated reactions (Codex emotes_anim.png): 16 rows, one per reaction, of
# 4 frames. Every frame of a row is cut with the same box, so the picture
# does not jump as the frames play.
if os.path.exists(os.path.join(SRC, "emotes_anim.png")):
    an = Image.open(os.path.join(SRC, "emotes_anim.png")).convert("RGBA")
    cell, cols, rows = 128, 4, 16
    cw, ch = an.width // cols, an.height // rows
    atlas = Image.new("RGBA", (cols * cell, rows * cell), (0, 0, 0, 0))
    for r in range(rows):
        frames = [an.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch)) for c in range(cols)]
        boxes = [f.getchannel("A").point(lambda a: 255 if a > 24 else 0).getbbox() for f in frames]
        boxes = [b for b in boxes if b]
        if not boxes:
            continue
        x0, y0 = min(b[0] for b in boxes), min(b[1] for b in boxes)
        x1, y1 = max(b[2] for b in boxes), max(b[3] for b in boxes)
        side = max(x1 - x0, y1 - y0)
        for c, f in enumerate(frames):
            sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
            sq.paste(f.crop((x0, y0, x1, y1)), ((side - (x1 - x0)) // 2, (side - (y1 - y0)) // 2))
            atlas.paste(sq.resize((cell - 6, cell - 6), Image.LANCZOS), (c * cell + 3, r * cell + 3))
    atlas.save(os.path.join(OUT, "emotes_anim.tga"))
    print("wrote emotes_anim", atlas.size)

# Champion emblem (Codex champion.png): shown when a game is won.
champ = Image.open(os.path.join(SRC, "champion.png")).convert("RGBA").resize((256, 256), Image.LANCZOS)
champ.save(os.path.join(OUT, "..", "champion.tga"))
print("wrote champion", champ.size)

# Achievement badges (Codex achievements.png, 4 x 2 cells) and leaderboard
# medals (medals.png, 3 cells: gold, silver, bronze; packed 4 wide here so
# the texture is a power of two).
ach = Image.open(os.path.join(SRC, "achievements.png")).convert("RGBA").resize((512, 256), Image.LANCZOS)
ach.save(os.path.join(OUT, "achievements.tga"))
med = Image.open(os.path.join(SRC, "medals.png")).convert("RGBA")
cw = med.width // 3
sheet = Image.new("RGBA", (512, 128), (0, 0, 0, 0))
for i in range(3):
    cell = med.crop((i * cw, 0, (i + 1) * cw, med.height)).resize((128, 128), Image.LANCZOS)
    sheet.alpha_composite(cell, (i * 128, 0))
sheet.save(os.path.join(OUT, "medals.tga"))
print("wrote achievements", ach.size, "medals", sheet.size)
