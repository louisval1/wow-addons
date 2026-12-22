"""Four-colour deck: recolour the card atlas (diamonds blue, clubs green).

python fourcolor.py <cards.blp or .png> <out.png>
Only ink pixels change: each pixel is fitted as parchment + t * (ink - parchment);
pixels that fit well are moved the same distance towards the new ink
(parchment, which fits only faintly, is left as it is). Portraits
are left alone (only the rank badge of J, Q and K is touched).
"""
import sys
import numpy as np
from PIL import Image

CW, CH = 156, 220
PAPER = np.array([246, 236, 210], np.float32)
JOBS = {2: ((214, 24, 32), (28, 86, 214)),     # diamonds: red -> blue
        3: ((20, 20, 24), (18, 128, 52))}      # clubs: black -> green


def recolour(cell, old, new, tol=34.0):
    rgb = cell[..., :3].astype(np.float32)
    ink, out = np.array(old, np.float32) - PAPER, np.array(new, np.float32) - PAPER
    d = rgb - PAPER
    t = np.clip((d @ ink) / (ink @ ink), 0, 1.15)
    resid = np.linalg.norm(d - t[..., None] * ink, axis=-1)
    # parchment shading also fits faintly: fade the change in from t 0.15 to 0.35
    w = np.clip((t - 0.15) / 0.2, 0, 1) * (resid < tol) * (cell[..., 3] > 200)
    rgb += (w * t)[..., None] * (out - ink)
    hit = w > 0
    cell[..., :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    return int(hit.sum())


def main(src, dst):
    a = np.array(Image.open(src).convert("RGBA"))
    for row, (old, new) in JOBS.items():
        for ci, rank in enumerate("23456789TJQKA"):
            x0, y0 = ci * CW, row * CH
            # face cards: only the rank badge in the top-left corner
            w, h = (56, 102) if rank in "JQK" else (CW, CH)
            cell = a[y0:y0 + h, x0:x0 + w]
            n = recolour(cell, old, new)
            assert n > 150, (row, rank, n)          # every card has ink to recolour
    Image.fromarray(a).save(dst)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
