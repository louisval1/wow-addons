# Fit Codex table/room art into the addon's textures.
import sys, os
import numpy as np
from PIL import Image
src, out, prev = sys.argv[1], sys.argv[2], sys.argv[3]

t = os.path.join(src, "table.png")
if os.path.exists(t):
    im = Image.open(t).convert("RGBA").resize((2048, 1024), Image.LANCZOS)
    W, H = 2048, 1024
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    cx, cy, ax, ay = W / 2, H / 2, 1016, 500
    dx = np.maximum(np.abs(xx - cx) - (ax - ay), 0)
    dist = np.sqrt(dx ** 2 + (yy - cy) ** 2) / ay
    alpha = np.clip(1 - (dist - 0.99) / 0.012, 0, 1)
    # also drop near-black corner fill that the mask might not catch
    arr = np.array(im).astype(np.float32)
    arr[..., 3] = alpha * 255
    im = Image.fromarray(arr.astype(np.uint8), "RGBA")
    im.save(f"{out}/table.tga"); im.save(f"{prev}/table.png")
    print("table ok")

r = os.path.join(src, "room.png")
if os.path.exists(r):
    im = Image.open(r).convert("RGBA")
    # crop to the window area's aspect (864 x 498), then fit the texture
    target = 864 / 498
    if im.width / im.height > target:
        w = int(im.height * target); x0 = (im.width - w) // 2
        im = im.crop((x0, 0, x0 + w, im.height))
    else:
        h = int(im.width / target); y0 = (im.height - h) // 2
        im = im.crop((0, y0, im.width, y0 + h))
    im = im.resize((2048, 1024), Image.LANCZOS)
    im.save(f"{out}/stone.tga"); im.save(f"{prev}/stone.png")
    print("room ok")
