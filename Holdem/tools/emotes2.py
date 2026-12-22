"""Packs the Codex emote art into art-source/emotes2.png (2048x1024, 8x4 cells of 256).

python emotes2.py art-source/emotes2_reactions.png art-source/emotes2_throw_a.png art-source/emotes2_throw_b.png art-source/emotes2.png
Rows 1-2: reactions 1-16. Row 3: throwables 17-24 in flight. Row 4: their landings.
"""
import sys
from PIL import Image

CELL = 256


def cells(path, cols, rows):
    im = Image.open(path).convert("RGBA")
    w, h = im.width // cols, im.height // rows
    return [im.crop((c * w, r * h, (c + 1) * w, (r + 1) * h)) for r in range(rows) for c in range(cols)]


def fit(piece, box):
    piece = piece.crop(piece.getbbox())
    k = box / max(piece.size)
    piece = piece.resize((max(1, round(piece.width * k)), max(1, round(piece.height * k))), Image.LANCZOS)
    out = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    out.paste(piece, ((CELL - piece.width) // 2, (CELL - piece.height) // 2), piece)
    return out


def main(reactions, a, b, dst):
    rx = cells(reactions, 4, 4)
    A, B = cells(a, 4, 2), cells(b, 5, 2)
    # A: tomato rose coin ale / landings.  B: snowball fish pie sack firework / landings.
    fly = [A[0], B[0], A[1], A[3], B[1], B[2], B[3], B[4]]
    land = [A[4], B[5], A[5], A[7], B[6], B[7], B[8], B[9]]
    sheet = Image.new("RGBA", (8 * CELL, 4 * CELL), (0, 0, 0, 0))
    for i, p in enumerate(rx):
        sheet.paste(fit(p, 224), ((i % 8) * CELL, (i // 8) * CELL))
    for i, p in enumerate(fly):
        sheet.paste(fit(p, 236), (i * CELL, 2 * CELL))
    for i, p in enumerate(land):
        sheet.paste(fit(p, 240), (i * CELL, 3 * CELL))
    for i in range(32):                       # nothing may touch a cell edge
        x, y = (i % 8) * CELL, (i // 8) * CELL
        bb = sheet.crop((x, y, x + CELL, y + CELL)).getchannel("A").getbbox()
        assert bb and bb[0] >= 6 and bb[1] >= 6 and bb[2] <= CELL - 6 and bb[3] <= CELL - 6, (i + 1, bb)
    sheet.save(dst)


if __name__ == "__main__":
    main(*sys.argv[1:5])
