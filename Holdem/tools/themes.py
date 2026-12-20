# Build per-theme textures from Codex art: table, control bar, and tinted buttons.
import sys, os
import numpy as np
from PIL import Image
src, media = sys.argv[1], sys.argv[2]
THEMES = ["horde", "alliance", "nightelf", "dwarf", "troll"]
COLORS = {"red": (0.78, 0.2, 0.2), "green": (0.25, 0.62, 0.28), "orange": (0.92, 0.52, 0.12), "gray": (0.42, 0.42, 0.46)}

def stadium_mask(im):
    W, H = im.size
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    k = W / 1024
    dx = np.maximum(np.abs(xx - W / 2) - (508 - 250) * k, 0)
    dist = np.sqrt(dx ** 2 + (yy - H / 2) ** 2) / (250 * k)
    arr = np.array(im).astype(np.float32)
    arr[..., 3] = np.clip(1 - (dist - 0.99) / 0.012, 0, 1) * 255
    return Image.fromarray(arr.astype(np.uint8), "RGBA")

def trim(im):
    box = im.split()[3].point(lambda v: 255 if v > 40 else 0).getbbox()
    return im.crop(box) if box else im

for t in THEMES:
    out = os.path.join(media, "themes", t)
    os.makedirs(out, exist_ok=True)
    tab = Image.open(os.path.join(src, f"table_{t}.png")).convert("RGBA").resize((2048, 1024), Image.LANCZOS)
    stadium_mask(tab).save(os.path.join(out, "table.tga"))
    con = trim(Image.open(os.path.join(src, f"console_{t}.png")).convert("RGBA")).resize((2048, 256), Image.LANCZOS)
    con.save(os.path.join(out, "console.tga"))
    btn = trim(Image.open(os.path.join(src, f"button_{t}.png")).convert("RGBA")).resize((512, 128), Image.LANCZOS)
    arr = np.array(btn).astype(np.float32)
    lum = arr[..., :3].mean(axis=2, keepdims=True) / 255
    for name, c in COLORS.items():
        a = arr.copy()
        # deep, saturated plates so the white button text stays readable
        a[..., :3] = (arr[..., :3] * 0.2 + lum * np.array(c) * 255 * 0.8) * 0.7
        Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA").save(os.path.join(out, f"btn_{name}.tga"))
    print("theme", t)
