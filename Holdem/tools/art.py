import sys, math, os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
OUT = sys.argv[1]
PREV = sys.argv[2]
BOLD = "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"
SERIF = "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"

def save(im, name):
    im.save(f"{OUT}/{name}.tga"); im.save(f"{PREV}/{name}.png")

# ---------- suit shapes on a unit box ----------
def suit_poly(d, s, x, y, w, col):
    """draw suit s in box (x,y,w,w)"""
    def P(px, py): return (x + px * w, y + py * w)
    def E(cx, cy, r): d.ellipse((x + (cx - r) * w, y + (cy - r) * w, x + (cx + r) * w, y + (cy + r) * w), fill=col)
    if s == "h":
        E(0.29, 0.36, 0.25); E(0.71, 0.36, 0.25)
        d.polygon([P(0.06, 0.46), P(0.5, 0.95), P(0.94, 0.46), P(0.5, 0.3)], fill=col)
    elif s == "d":
        d.polygon([P(0.5, 0.02), P(0.9, 0.5), P(0.5, 0.98), P(0.1, 0.5)], fill=col)
    elif s == "s":
        E(0.29, 0.58, 0.23); E(0.71, 0.58, 0.23)
        d.polygon([P(0.07, 0.5), P(0.5, 0.03), P(0.93, 0.5), P(0.5, 0.7)], fill=col)
        d.polygon([P(0.5, 0.6), P(0.3, 0.98), P(0.7, 0.98)], fill=col)
    elif s == "c":
        E(0.5, 0.28, 0.21); E(0.27, 0.6, 0.21); E(0.73, 0.6, 0.21)
        d.rectangle((x + 0.42 * w, y + 0.35 * w, x + 0.58 * w, y + 0.7 * w), fill=col)
        d.polygon([P(0.5, 0.58), P(0.3, 0.98), P(0.7, 0.98)], fill=col)

RED = (214, 24, 32, 255); BLACK = (20, 20, 24, 255)

# ---------- card atlas: 13 x 4 cells of 156x220 in 2048x1024 ----------
# Parchment faces with a gold frame. Face cards carry original portraits:
# hearts Night Elves, clubs Dwarves, spades Orcs, diamonds Trolls.
import portraits
SS = 2
CW, CH = 156, 220
GOLD = (196, 152, 62, 255); GOLD_D = (120, 86, 30, 255)
SUIT_RACE = {"h": "NIGHTELF", "c": "DWARF", "s": "ORC", "d": "TROLL"}
def parchment(w, h, seed):
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    n = rng.normal(0, 1, (h // 16 + 2, w // 16 + 2)).astype(np.float32)
    n = np.array(Image.fromarray(((n - n.min()) / (n.max() - n.min()) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)).astype(np.float32) / 255
    vign = np.sqrt(((xx - w / 2) / (w / 2)) ** 2 + ((yy - h / 2) / (h / 2)) ** 2)
    base = np.array([246, 236, 210], np.float32)
    col = base[None, None, :] * (1 - 0.06 * n[..., None]) - 26 * np.clip(vign - 0.6, 0, 1)[..., None]
    a = np.full((h, w, 1), 255, np.float32)
    return Image.fromarray(np.clip(np.concatenate([col, a], 2), 0, 255).astype(np.uint8), "RGBA")

ART_SRC = os.environ.get("ART_SRC", "")
def codex_art(name, w, h):
    """Codex-made art if present: centre-crop to the window's aspect, then resize."""
    path = os.path.join(ART_SRC, name)
    if not ART_SRC or not os.path.exists(path):
        return None
    im = Image.open(path).convert("RGBA")
    tw = im.height * w / h
    if tw <= im.width:
        x0 = (im.width - tw) / 2
        im = im.crop((int(x0), 0, int(x0 + tw), im.height))
    else:
        th = im.width * h / w
        im = im.crop((0, 0, im.width, int(th)))     # keep the top (heads)
    return im.resize((int(w), int(h)), Image.LANCZOS)

atlas = Image.new("RGBA", (2048 * SS, 1024 * SS), (0, 0, 0, 0))
d = ImageDraw.Draw(atlas)
U = 2 * SS    # old 78x110 layout units -> pixels
rank_font = ImageFont.truetype(SERIF, 36 * U)
ten_font = ImageFont.truetype(SERIF, 30 * U)
badge_font = ImageFont.truetype(SERIF, 24 * U)
paper = parchment(CW * SS, CH * SS, 5)
for row, s in enumerate("shdc"):
    col = RED if s in "hd" else BLACK
    for ci, r in enumerate("23456789TJQKA"):
        x0, y0 = ci * CW * SS, row * CH * SS
        m = 2 * U
        box = (x0 + m, y0 + m, x0 + CW * SS - m, y0 + CH * SS - m)
        mask = Image.new("L", (CW * SS, CH * SS), 0)
        ImageDraw.Draw(mask).rounded_rectangle((m, m, CW * SS - m, CH * SS - m), radius=9 * U, fill=255)
        atlas.paste(paper, (x0, y0), mask)
        if r in "JQK":
            # full-height portrait window inside the gold frame
            wx0, wy0, wx1, wy1 = x0 + 6 * U, y0 + 6 * U, x0 + CW * SS - 6 * U, y0 + CH * SS - 6 * U
            art = codex_art(f"{r}_{s}.png", wx1 - wx0, wy1 - wy0) or portraits.window(SUIT_RACE[s], r, wx1 - wx0, wy1 - wy0)
            wm = Image.new("L", art.size, 0)
            ImageDraw.Draw(wm).rounded_rectangle((0, 0, art.size[0] - 1, art.size[1] - 1), radius=6 * U, fill=255)
            atlas.paste(art, (wx0, wy0), wm)
            d.rounded_rectangle((wx0, wy0, wx1, wy1), radius=6 * U, outline=GOLD, width=U)
            # rank badge in the corner
            d.rounded_rectangle((x0 + 4 * U, y0 + 4 * U, x0 + 27 * U, y0 + 50 * U), radius=5 * U, fill=(246, 236, 210, 245), outline=GOLD_D, width=U)
            d.text((x0 + 15.5 * U, y0 + 18 * U), r, font=badge_font, fill=col, anchor="mm")
            suit_poly(d, s, x0 + 9 * U, y0 + 31 * U, 13 * U, col)
        else:
            d.rounded_rectangle((box[0] + 4 * U, box[1] + 4 * U, box[2] - 4 * U, box[3] - 4 * U), radius=6 * U, outline=GOLD, width=U)
            txt = "10" if r == "T" else r
            f = ten_font if r == "T" else rank_font
            d.text((x0 + 9 * U, y0 + 5 * U), txt, font=f, fill=col)
            suit_poly(d, s, x0 + 11 * U, y0 + 47 * U, 18 * U, col)
            suit_poly(d, s, x0 + 33 * U, y0 + 60 * U, 38 * U, col)
        d.rounded_rectangle(box, radius=9 * U, outline=GOLD_D, width=U)
atlas = atlas.resize((2048, 1024), Image.LANCZOS)
save(atlas, "cards")

# ---------- card back 128x256 (card occupies the top-left 117x165) ----------
def card_back():
    W, H = 117, 165
    im = Image.new("RGBA", (128 * SS, 256 * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((2 * SS, 2 * SS, W * SS - 2 * SS, H * SS - 2 * SS), radius=13 * SS, fill=(22, 26, 58, 255), outline=GOLD_D, width=2 * SS)
    inner = (10 * SS, 10 * SS, W * SS - 10 * SS, H * SS - 10 * SS)
    pat = Image.new("RGBA", im.size, (0, 0, 0, 0)); pd = ImageDraw.Draw(pat)
    pd.rounded_rectangle(inner, radius=7 * SS, fill=(30, 40, 92, 255))
    step = 14 * SS
    for k in range(-40, 40):
        o = k * step
        pd.line((o, 0, o + 300 * SS, 300 * SS), fill=(70, 70, 120, 255), width=SS)
        pd.line((o, 300 * SS, o + 300 * SS, 0), fill=(70, 70, 120, 255), width=SS)
    mask = Image.new("L", im.size, 0); ImageDraw.Draw(mask).rounded_rectangle(inner, radius=7 * SS, fill=255)
    im.paste(pat, (0, 0), mask)
    d.rounded_rectangle(inner, radius=7 * SS, outline=GOLD, width=2 * SS)
    d.rounded_rectangle((inner[0] + 5 * SS, inner[1] + 5 * SS, inner[2] - 5 * SS, inner[3] - 5 * SS), radius=5 * SS, outline=GOLD_D, width=SS)
    # corner diamonds
    for cx, cy in [(inner[0], inner[1]), (inner[2], inner[1]), (inner[0], inner[3]), (inner[2], inner[3])]:
        r = 6 * SS
        d.polygon([(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)], fill=GOLD)
    # centre medallion (the addon draws a faction crest inside it)
    cx, cy, rr = W * SS / 2, H * SS / 2, 30 * SS
    d.ellipse((cx - rr - 4 * SS, cy - rr - 4 * SS, cx + rr + 4 * SS, cy + rr + 4 * SS), fill=GOLD_D)
    d.ellipse((cx - rr - 2 * SS, cy - rr - 2 * SS, cx + rr + 2 * SS, cy + rr + 2 * SS), fill=GOLD)
    d.ellipse((cx - rr, cy - rr, cx + rr, cy + rr), fill=(14, 16, 36, 255))
    return im.resize((128, 256), Image.LANCZOS)
save(card_back(), "cardback")

# ---------- tavern table 1024x512: carved wood rim, gold trim, green felt ----------
def table():
    W, H = 1024, 512
    rng = np.random.default_rng(11)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    cx, cy = W / 2, H / 2
    def stadium(ax, ay):
        r = ay
        dx = np.maximum(np.abs(xx - cx) - (ax - r), 0)
        dy = np.abs(yy - cy)
        return np.sqrt(dx ** 2 + dy ** 2) / r
    outer = stadium(508, 250)
    felt = stadium(452, 196)
    img = np.zeros((H, W, 4), np.float32)
    ang = np.arctan2(yy - cy, (xx - cx) * 0.5)
    grain = np.sin(outer * 90 + np.sin(ang * 7) * 2) * 0.5 + 0.5
    grain = grain * 0.6 + 0.4 * np.sin(outer * 23 + 1.3) ** 2
    wood_l = np.array([122, 74, 38]); wood_d = np.array([58, 32, 16])
    col = wood_d + (wood_l - wood_d) * grain[..., None]
    inner_r = 196 / 250
    u = np.clip((outer - inner_r) / (1 - inner_r), 0, 1)
    bevel = 0.75 + 0.55 * np.sin(u * np.pi)
    col = col * bevel[..., None]
    col = col * (1.05 - 0.25 * (yy / H))[..., None]
    img[..., :3] = col
    img[..., 3] = np.clip(1 - (outer - 0.99) / 0.01, 0, 1) * 255
    def ring(dist, at, width, color, strength=1.0):
        m = np.exp(-((dist - at) / width) ** 2) * strength
        for k in range(3): img[..., k] = img[..., k] * (1 - m) + color[k] * m
    ring(outer, 0.975, 0.007, (205, 160, 70))
    fr = np.sqrt(((xx - cx) / 452) ** 2 + ((yy - cy) / 196) ** 2)
    tt = np.clip(fr, 0, 1.2)
    noise = rng.normal(0, 1, (H, W)).astype(np.float32)
    c0 = np.array([34, 108, 58]); c1 = np.array([10, 46, 24])
    fcol = c0 * (1 - tt[..., None] * 0.85) + c1 * (tt[..., None] * 0.85) + noise[..., None] * 3
    fa = np.clip(1 - (felt - 0.995) / 0.01, 0, 1)
    for k in range(3): img[..., k] = img[..., k] * (1 - fa) + fcol[..., k] * fa
    edge = np.clip((felt - 0.88) / 0.12, 0, 1) * fa
    for k in range(3): img[..., k] *= (1 - 0.45 * edge)
    ring(felt, 1.0, 0.012, (220, 175, 80))
    ring(felt, 1.025, 0.006, (120, 85, 35))
    ring(felt, 0.84, 0.004, (190, 150, 70), 0.45)
    cr = np.sqrt(((xx - cx) / 120) ** 2 + ((yy - cy) / 120) ** 2)
    ring(cr, 1.0, 0.012, (190, 150, 70), 0.25)
    ring(cr, 0.9, 0.006, (190, 150, 70), 0.2)
    im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGBA")
    d = ImageDraw.Draw(im)
    for i in range(24):
        a = i / 24 * 2 * math.pi
        r1, r2 = 108, (120 if i % 2 else 124)
        d.line((cx + math.cos(a) * r1, cy + math.sin(a) * r1, cx + math.cos(a) * r2, cy + math.sin(a) * r2), fill=(190, 150, 70, 70), width=2)
    # gold studs along the middle of the rim
    rr = (250 + 196) / 2 + 4
    straight = 508 - 250
    pts = []
    for i in range(9):
        x = cx - straight + i * (2 * straight / 8)
        pts += [(x, cy - rr), (x, cy + rr)]
    for i in range(1, 8):
        a = -math.pi / 2 + i * math.pi / 8
        pts += [(cx + straight + math.cos(a) * rr, cy + math.sin(a) * rr), (cx - straight - math.cos(a) * rr, cy + math.sin(a) * rr)]
    for x, y in pts:
        d.ellipse((x - 5, y - 5, x + 5, y + 5), fill=(230, 190, 90, 255), outline=(110, 75, 30, 255))
        d.ellipse((x - 2, y - 3, x + 1, y), fill=(255, 240, 190, 255))
    return im
save(table(), "table")

# ---------- stone tavern wall 512x512 ----------
def stone():
    W = 512
    rng = np.random.default_rng(5)
    im = Image.new("RGBA", (W, W), (30, 26, 24, 255))
    d = ImageDraw.Draw(im)
    rowh = 48
    for row in range(W // rowh + 1):
        y = row * rowh
        x = -(row % 2) * 48
        while x < W:
            w = int(rng.integers(80, 130))
            base = int(rng.integers(70, 96))
            d.rounded_rectangle((x + 3, y + 3, x + w - 3, y + rowh - 3), radius=8, fill=(base, base - 6, base - 12, 255))
            x += w
    arr = np.array(im).astype(np.float32)
    arr[..., :3] += rng.normal(0, 6, (W, W, 1))
    yy, xx = np.mgrid[0:W, 0:W].astype(np.float32)
    v = np.sqrt(((xx - W / 2) / (W / 2)) ** 2 + ((yy - W * 0.45) / (W / 2)) ** 2)
    arr[..., 0] *= np.clip(1.15 - 0.55 * v, 0.35, 1.2)
    arr[..., 1] *= np.clip(1.05 - 0.55 * v, 0.33, 1.1)
    arr[..., 2] *= np.clip(0.95 - 0.55 * v, 0.3, 1.0)
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")
save(stone(), "stone")

# ---------- rounded white shapes for tinting ----------
def rounded(w, h, r, cw, ch, grad=None, outline=None):
    im = Image.new("RGBA", (cw * SS, ch * SS), (0, 0, 0, 0))
    mask = Image.new("L", im.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((SS, SS, w * SS - SS, h * SS - SS), radius=r * SS, fill=255)
    fill = Image.new("RGBA", im.size, (255, 255, 255, 255))
    if grad:
        arr = np.array(fill).astype(np.float32)
        ys = np.arange(im.size[1])[:, None] / (h * SS)
        g = grad[0] + (grad[1] - grad[0]) * np.clip(ys, 0, 1)
        arr[..., :3] *= g[..., None]
        fill = Image.fromarray(arr.astype(np.uint8), "RGBA")
    im.paste(fill, (0, 0), mask)
    if outline:
        ImageDraw.Draw(im).rounded_rectangle((SS, SS, w * SS - SS, h * SS - SS), radius=r * SS, outline=outline, width=2 * SS)
    return im.resize((cw, ch), Image.LANCZOS)
# Plate: 256x64, dark with subtle gradient (drawn dark directly)
plate = rounded(256, 64, 10, 256, 64, grad=(0.24, 0.10), outline=(90, 90, 100, 255))
save(plate, "plate")
# Button: 256x64 white->grey gradient, tinted in game
save(rounded(256, 64, 12, 256, 64, grad=(1.0, 0.62), outline=(255, 255, 255, 120)), "button")
# Tag: 256x32
save(rounded(256, 32, 4, 256, 32, grad=(1.0, 0.78)), "tag")

# ---------- circles ----------
def circle(size, fill=(255, 255, 255, 255), ring=None):
    im = Image.new("RGBA", (size * SS, size * SS), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    if fill: d.ellipse((SS, SS, size * SS - SS, size * SS - SS), fill=fill)
    if ring: d.ellipse((SS, SS, size * SS - SS, size * SS - SS), outline=ring[0], width=ring[1] * SS)
    return im.resize((size, size), Image.LANCZOS)
save(circle(64), "circlemask")
save(circle(64, fill=None, ring=((255, 255, 255, 255), 4)), "ring")

# dealer button
def dealer():
    S = 64
    im = Image.new("RGBA", (S * SS, S * SS), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    d.ellipse((2 * SS, 4 * SS, S * SS - 2 * SS, S * SS - 0), fill=(0, 0, 0, 110))
    d.ellipse((2 * SS, 2 * SS, S * SS - 2 * SS, S * SS - 4 * SS), fill=(245, 245, 240, 255), outline=(170, 170, 170, 255), width=2 * SS)
    f = ImageFont.truetype(BOLD, 34 * SS)
    bb = d.textbbox((0, 0), "D", font=f)
    d.text(((S * SS - (bb[2] - bb[0])) / 2 - bb[0], (S * SS - 4 * SS - (bb[3] - bb[1])) / 2 - bb[1]), "D", font=f, fill=(30, 30, 30, 255))
    return im.resize((S, S), Image.LANCZOS)
save(dealer(), "dealer")

# chip stack 64x64 (three chips: red, blue, purple, stacked)
def chips():
    S = 64
    im = Image.new("RGBA", (S * SS, S * SS), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    cols = [(200, 30, 40), (40, 90, 200), (130, 50, 170), (30, 150, 70)]
    def chip(cx, cy, col):
        w, h, th = 26 * SS, 9 * SS, 4 * SS
        for k in range(3):
            y = cy - k * th
            dark = tuple(int(c * 0.6) for c in col)
            d.ellipse((cx - w, y - h + th, cx + w, y + h + th), fill=dark + (255,))
            d.rectangle((cx - w, y, cx + w, y + th), fill=dark + (255,))
            d.ellipse((cx - w, y - h, cx + w, y + h), fill=col + (255,), outline=(255, 255, 255, 230), width=SS)
            d.ellipse((cx - w * 0.55, y - h * 0.55, cx + w * 0.55, y + h * 0.55), outline=(255, 255, 255, 200), width=SS)
    chip(22 * SS, 44 * SS, cols[0]); chip(42 * SS, 48 * SS, cols[1]); chip(32 * SS, 30 * SS, cols[2])
    return im.resize((S, S), Image.LANCZOS)
save(chips(), "chips")
print("art ok")
