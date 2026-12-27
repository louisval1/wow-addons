# Draws Pocket Murloc's small UI textures (particles, panels, pill buttons, speech
# bubble, wave, mini-pet bubble) as TGA files in Media/.
#   python3 tools/fx.py            then   python3 tools/blp.py Media
import math, os
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "Media")
SS = 4  # supersampling


def canvas(w, h):
    return Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))


def down(im, w, h):
    return im.resize((w, h), Image.LANCZOS)


def save(im, name):
    im.save(os.path.join(OUT, name + ".tga"))


def soft_circle(size, color, power=1.6):
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    px = im.load()
    c = (size - 1) / 2
    for y in range(size):
        for x in range(size):
            d = math.hypot(x - c, y - c) / c
            a = max(0.0, 1 - d) ** power
            px[x, y] = (color[0], color[1], color[2], int(255 * a))
    return im


def star(d, cx, cy, r1, r2, n, fill):
    pts = []
    for i in range(n * 2):
        r = r1 if i % 2 == 0 else r2
        a = math.pi * i / n - math.pi / 2
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    d.polygon(pts, fill=fill)


def heart(d, cx, cy, s, fill):
    pts = []
    for i in range(100):
        t = 2 * math.pi * i / 100
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((cx + x * s, cy - y * s))
    d.polygon(pts, fill=fill)


def fx_sheet():
    C = 64
    sheet = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    cells = []
    # 1 bubble
    im = canvas(C, C); d = ImageDraw.Draw(im); s = SS
    d.ellipse([6 * s, 6 * s, 58 * s, 58 * s], outline=(220, 245, 255, 235), width=4 * s, fill=(160, 220, 255, 60))
    d.ellipse([16 * s, 14 * s, 28 * s, 24 * s], fill=(255, 255, 255, 220))
    cells.append(im)
    # 2 sparkle
    im = canvas(C, C); d = ImageDraw.Draw(im)
    star(d, 32 * s, 32 * s, 30 * s, 6 * s, 4, (255, 255, 255, 255))
    cells.append(im)
    # 3 heart
    im = canvas(C, C); d = ImageDraw.Draw(im)
    heart(d, 32 * s, 30 * s, 1.75 * s, (120, 10, 30, 255))
    heart(d, 32 * s, 30 * s, 1.5 * s, (240, 60, 90, 255))
    d.ellipse([18 * s, 18 * s, 26 * s, 26 * s], fill=(255, 200, 210, 230))
    cells.append(im)
    # 4 note
    im = canvas(C, C); d = ImageDraw.Draw(im)
    d.ellipse([14 * s, 38 * s, 32 * s, 52 * s], fill=(255, 255, 255, 255))
    d.rectangle([28 * s, 12 * s, 32 * s, 46 * s], fill=(255, 255, 255, 255))
    d.polygon([(32 * s, 12 * s), (48 * s, 20 * s), (48 * s, 28 * s), (32 * s, 20 * s)], fill=(255, 255, 255, 255))
    cells.append(im)
    # 5 puff
    im = canvas(C, C); d = ImageDraw.Draw(im)
    for (x, y, r) in [(24, 36, 14), (38, 34, 15), (31, 24, 14), (32, 40, 13)]:
        d.ellipse([(x - r) * s, (y - r) * s, (x + r) * s, (y + r) * s], fill=(255, 255, 255, 220))
    cells.append(im)
    # 6 stink wave
    im = canvas(C, C); d = ImageDraw.Draw(im)
    for k in range(2):
        pts = [(22 * s + k * 18 * s + 6 * s * math.sin(i / 6), (56 - i) * s) for i in range(0, 46)]
        d.line(pts, fill=(255, 255, 255, 230), width=4 * s)
    cells.append(im)
    # 7 Z
    im = canvas(C, C); d = ImageDraw.Draw(im)
    z = [(14, 14), (50, 14), (50, 20), (24, 46), (50, 46), (50, 52), (14, 52), (14, 46), (40, 20), (14, 20)]
    d.polygon([(x * s, y * s) for x, y in z], fill=(255, 255, 255, 255), outline=(40, 60, 120, 255))
    cells.append(im)
    # 8 drop
    im = canvas(C, C); d = ImageDraw.Draw(im)
    d.ellipse([18 * s, 26 * s, 46 * s, 54 * s], fill=(255, 255, 255, 240))
    d.polygon([(32 * s, 8 * s), (19 * s, 36 * s), (45 * s, 36 * s)], fill=(255, 255, 255, 240))
    cells.append(im)
    # 9 glow
    cells.append(soft_circle(C * SS, (255, 235, 170), 1.8))
    # 10 star
    im = canvas(C, C); d = ImageDraw.Draw(im)
    star(d, 32 * s, 33 * s, 28 * s, 12 * s, 5, (255, 220, 90, 255))
    cells.append(im)
    # 11 left arrow, 12 right arrow (gold with dark edge)
    for flip in (True, False):
        im = canvas(C, C); d = ImageDraw.Draw(im)
        pts = [(10, 32), (34, 10), (34, 22), (54, 22), (54, 42), (34, 42), (34, 54)]
        if not flip:
            pts = [(64 - x, y) for x, y in pts]
        d.polygon([(x * s, y * s) for x, y in pts], fill=(255, 205, 80, 255), outline=(90, 50, 10, 255))
        cells.append(im)
    # 13 ring
    im = canvas(C, C); d = ImageDraw.Draw(im)
    d.ellipse([4 * s, 4 * s, 60 * s, 60 * s], outline=(255, 255, 255, 255), width=4 * s)
    cells.append(im)
    # 14 bang "!"
    im = canvas(C, C); d = ImageDraw.Draw(im)
    d.rounded_rectangle([26 * s, 6 * s, 38 * s, 40 * s], radius=6 * s, fill=(255, 255, 255, 255))
    d.ellipse([25 * s, 45 * s, 39 * s, 59 * s], fill=(255, 255, 255, 255))
    cells.append(im)
    # 15 dot (soft disc, used for shadows and pearls)
    im = canvas(C, C); d = ImageDraw.Draw(im)
    d.ellipse([2 * s, 2 * s, 62 * s, 62 * s], fill=(255, 255, 255, 255))
    im = im.filter(ImageFilter.GaussianBlur(2 * s))
    cells.append(im)
    # 16 question
    im = canvas(C, C); d = ImageDraw.Draw(im)
    d.arc([18 * s, 6 * s, 46 * s, 32 * s], 180, 90, fill=(255, 255, 255, 255), width=6 * s)
    d.rectangle([29 * s, 30 * s, 35 * s, 42 * s], fill=(255, 255, 255, 255))
    d.ellipse([27 * s, 46 * s, 37 * s, 56 * s], fill=(255, 255, 255, 255))
    cells.append(im)
    for i, im in enumerate(cells):
        sheet.paste(down(im, C, C), ((i % 4) * C, (i // 4) * C))
    save(sheet, "fx")


def panel():
    w, h = 512, 256
    im = canvas(w, h); d = ImageDraw.Draw(im); s = SS
    d.rounded_rectangle([2 * s, 2 * s, (w - 3) * s, (h - 3) * s], radius=26 * s, fill=(180, 140, 60, 255))
    d.rounded_rectangle([6 * s, 6 * s, (w - 7) * s, (h - 7) * s], radius=22 * s, fill=(12, 30, 48, 226))
    d.rounded_rectangle([9 * s, 9 * s, (w - 10) * s, (h - 10) * s], radius=20 * s, outline=(90, 170, 170, 120), width=2 * s)
    save(down(im, w, h), "panel")


def pill():
    w, h = 256, 64
    im = canvas(w, h); d = ImageDraw.Draw(im); s = SS
    d.rounded_rectangle([2 * s, 2 * s, (w - 3) * s, (h - 3) * s], radius=30 * s, fill=(200, 160, 70, 255))
    d.rounded_rectangle([6 * s, 6 * s, (w - 7) * s, (h - 7) * s], radius=26 * s, fill=(20, 92, 100, 245))
    d.rounded_rectangle([10 * s, 8 * s, (w - 11) * s, 30 * s], radius=14 * s, fill=(255, 255, 255, 40))
    save(down(im, w, h), "pill")


def bubble():
    w, h = 128, 128
    im = canvas(w, h); d = ImageDraw.Draw(im); s = SS
    d.polygon([(40 * s, 100 * s), (64 * s, 100 * s), (34 * s, 124 * s)], fill=(60, 60, 70, 255))
    d.rounded_rectangle([4 * s, 4 * s, 124 * s, 104 * s], radius=34 * s, fill=(60, 60, 70, 255))
    d.polygon([(43 * s, 96 * s), (62 * s, 96 * s), (38 * s, 117 * s)], fill=(255, 255, 250, 255))
    d.rounded_rectangle([8 * s, 8 * s, 120 * s, 100 * s], radius=30 * s, fill=(255, 255, 250, 255))
    save(down(im, w, h), "bubble")


def wave():
    w, h = 512, 256
    W, H = w * SS, h * SS
    # Top profile: a long swell rising to a crest that curls forward.
    top = []
    for i in range(0, 83):
        k = i / 82
        x = 0.82 * w * k
        top.append((x, h * (0.78 - 0.58 * k ** 2.2) + 4 * math.sin(k * 11)))
    lip = [(0.86 * w, 0.13 * h), (0.91 * w, 0.14 * h), (0.955 * w, 0.22 * h), (0.965 * w, 0.32 * h),
           (0.93 * w, 0.36 * h), (0.9 * w, 0.32 * h)]
    face = [(0.885 * w, 0.42 * h), (0.9 * w, 0.6 * h), (0.94 * w, 0.8 * h), (0.99 * w, h)]
    outline = [(0, h)] + top + lip + face
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).polygon([(x * SS, y * SS) for x, y in outline], fill=255)
    body = Image.new("RGBA", (W, H))
    bd = ImageDraw.Draw(body)
    for y in range(H):
        k = y / H
        c = (int(70 - 40 * k), int(175 - 60 * k), int(230 - 30 * k), 235)
        bd.line([(0, y), (W, y)], fill=c)
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    im.paste(body, (0, 0), mask)
    d = ImageDraw.Draw(im)
    # inner lighter band under the crest, foam along the top and the lip
    band = [(x, y + 18) for x, y in top[20:]]
    d.line([(x * SS, y * SS) for x, y in band], fill=(150, 225, 250, 200), width=8 * SS, joint="curve")
    d.line([(x * SS, y * SS) for x, y in top + lip], fill=(245, 252, 255, 255), width=9 * SS, joint="curve")
    d.line([(x * SS, y * SS) for x, y in lip[3:] + face[:2]], fill=(225, 245, 255, 230), width=6 * SS, joint="curve")
    rng = __import__("random").Random(4)
    for i in range(26):
        k = rng.random()
        x, y = top[int(k * (len(top) - 1))]
        r = rng.uniform(3, 8)
        d.ellipse([(x - r) * SS, (y - r - 4) * SS, (x + r) * SS, (y + r - 4) * SS], fill=(255, 255, 255, 235))
    for i in range(10):
        x = rng.uniform(0.84, 0.99) * w; y = rng.uniform(0.02, 0.14) * h; r = rng.uniform(2, 5)
        d.ellipse([(x - r) * SS, (y - r) * SS, (x + r) * SS, (y + r) * SS], fill=(255, 255, 255, 220))
    im = down(im, w, h)
    a = im.getchannel("A")
    px = a.load()
    for y in range(h):
        for x in range(w):
            k = min(1.0, x / (w * 0.5))
            px[x, y] = int(px[x, y] * k * k)
    im.putalpha(a)
    save(im, "wave")


def mini():
    # A round window onto the shore scene, with a gold rim and glass shine.
    w = 128
    src = os.path.join(os.path.dirname(__file__), "..", "art-source", "bg_shore.png")
    scene = Image.open(src).convert("RGBA")
    sw, sh = scene.size
    box = int(sh * 0.62)
    cx = sw // 2
    scene = scene.crop((cx - box // 2, sh - box, cx + box // 2, sh)).resize((112 * SS, 112 * SS), Image.LANCZOS)
    im = canvas(w, w)
    mask = Image.new("L", (112 * SS, 112 * SS), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, 112 * SS - 1, 112 * SS - 1], fill=255)
    im.paste(scene, (8 * SS, 8 * SS), mask)
    d = ImageDraw.Draw(im)
    d.ellipse([4 * SS, 4 * SS, 124 * SS, 124 * SS], outline=(120, 80, 20, 255), width=7 * SS)
    d.ellipse([5 * SS, 5 * SS, 123 * SS, 123 * SS], outline=(235, 190, 80, 255), width=4 * SS)
    shine = Image.new("RGBA", im.size, (0, 0, 0, 0))
    ImageDraw.Draw(shine).ellipse([24 * SS, 14 * SS, 64 * SS, 34 * SS], fill=(255, 255, 255, 70))
    im.alpha_composite(shine.filter(ImageFilter.GaussianBlur(3 * SS)))
    save(down(im, w, w), "mini")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    fx_sheet(); panel(); pill(); bubble(); wave(); mini()
    print("fx done")
