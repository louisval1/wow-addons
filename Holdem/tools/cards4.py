# Four-colour deck: the same card art with blue diamonds and green clubs,
# so suits can be told apart at a glance. Reads Media/cards.blp and writes
# Media/cards4.tga (run tools/blp.py on it afterwards).
#
#   python3 tools/cards4.py
#
# Number cards and aces are recoloured whole; on the painted J/Q/K only the
# corner tab with the letter and pip is touched, never the painting.
import os
import numpy as np
from PIL import Image

HERE = os.path.dirname(__file__)
MEDIA = os.path.join(HERE, "..", "Media")
CW, CH = 156, 220
BLUE = np.array([24, 92, 214], float)
GREEN = np.array([18, 132, 58], float)

im = Image.open(os.path.join(MEDIA, "cards.blp")).convert("RGBA")
a = np.array(im).astype(float)


def recolour(cell, kind):
    rgb = cell[..., :3]
    paper = np.array([236.0, 228.0, 204.0])
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    if kind == "d":      # how red the pixel is
        t = np.clip((r - np.maximum(g, b) - 60) / 100.0, 0, 1)
        ink = BLUE
    else:                # how dark and grey it is
        dark = 1 - rgb.max(axis=2) / 200.0
        grey = 1 - (rgb.max(axis=2) - rgb.min(axis=2)) / 60.0
        t = np.clip(dark, 0, 1) * np.clip(grey, 0, 1)
        t = np.clip(t * 1.25, 0, 1)
        ink = GREEN
    t = t[..., None]
    base = np.where(t > 0.02, paper, rgb)                      # what was under the ink
    out = rgb * (t <= 0.02) + (base * (1 - t) + ink * t) * (t > 0.02)
    cell[..., :3] = out


for row, kind in ((2, "d"), (3, "c")):
    for col in range(13):
        x, y = col * CW, row * CH
        face = col in (9, 10, 11)
        if face:
            cell = a[y:y + 104, x:x + 50]          # the corner tab only
        else:
            cell = a[y:y + CH, x:x + CW]
        recolour(cell, kind)

out = Image.fromarray(a.clip(0, 255).astype(np.uint8), "RGBA")
out.save(os.path.join(MEDIA, "cards4.tga"))
print("wrote cards4", out.size)
