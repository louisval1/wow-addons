# Original faction-styled card backs (256x512 canvas, card in the top-left 234x330).
import sys, math
from PIL import Image, ImageDraw
SS = 3
W, H = 234, 330
def P(x, y): return (x * SS, y * SS)
def base(bg, pat, frame, frame_d):
    im = Image.new("RGBA", (256 * SS, 512 * SS), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    d.rounded_rectangle((*P(3, 3), *P(W - 3, H - 3)), radius=24 * SS, fill=bg, outline=frame_d, width=4 * SS)
    inner = (*P(18, 18), *P(W - 18, H - 18))
    patl = Image.new("RGBA", im.size, (0, 0, 0, 0)); pd = ImageDraw.Draw(patl)
    pd.rounded_rectangle(inner, radius=14 * SS, fill=pat[0])
    step = 26 * SS
    for k in range(-40, 40):
        o = k * step
        pd.line((o, 0, o + 600 * SS, 600 * SS), fill=pat[1], width=2 * SS)
        pd.line((o, 600 * SS, o + 600 * SS, 0), fill=pat[1], width=2 * SS)
    mask = Image.new("L", im.size, 0); ImageDraw.Draw(mask).rounded_rectangle(inner, radius=14 * SS, fill=255)
    im.paste(patl, (0, 0), mask)
    d.rounded_rectangle(inner, radius=14 * SS, outline=frame, width=4 * SS)
    d.rounded_rectangle((*P(28, 28), *P(W - 28, H - 28)), radius=10 * SS, outline=frame_d, width=2 * SS)
    for cx, cy in [(18, 18), (W - 18, 18), (18, H - 18), (W - 18, H - 18)]:
        r = 11
        d.polygon([P(cx, cy - r), P(cx + r, cy), P(cx, cy + r), P(cx - r, cy)], fill=frame, outline=frame_d)
    return im, d

def alliance():
    GOLD, GOLD_D = (214, 170, 70, 255), (120, 86, 30, 255)
    im, d = base((18, 26, 64, 255), ((26, 42, 100, 255), (52, 66, 130, 255)), GOLD, GOLD_D)
    cx, cy = W / 2, H / 2
    # radiant sunburst
    for i in range(16):
        a = i / 16 * 2 * math.pi
        d.polygon([P(cx, cy), P(cx + math.cos(a - 0.08) * 92, cy + math.sin(a - 0.08) * 92), P(cx + math.cos(a + 0.08) * 92, cy + math.sin(a + 0.08) * 92)], fill=(60, 80, 150, 255))
    # kite shield
    shield = [P(cx - 52, cy - 66), P(cx + 52, cy - 66), P(cx + 52, cy + 6), P(cx, cy + 78), P(cx - 52, cy + 6)]
    d.polygon(shield, fill=GOLD_D)
    inner = [P(cx - 44, cy - 58), P(cx + 44, cy - 58), P(cx + 44, cy + 2), P(cx, cy + 66), P(cx - 44, cy + 2)]
    d.polygon(inner, fill=(36, 70, 160, 255))
    d.line([P(cx - 44, cy - 58), P(cx + 44, cy - 58), P(cx + 44, cy + 2), P(cx, cy + 66), P(cx - 44, cy + 2), P(cx - 44, cy - 58)], fill=GOLD, width=5 * SS)
    # gold rampant-style emblem: a crowned star over a chevron
    d.polygon([P(cx - 40, cy + 6), P(cx, cy - 22), P(cx + 40, cy + 6), P(cx + 40, cy + 20), P(cx, cy - 8), P(cx - 40, cy + 20)], fill=GOLD)
    star = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        r = 22 if i % 2 == 0 else 9
        star.append(P(cx + math.cos(a) * r, cy - 34 + math.sin(a) * r))
    d.polygon(star, fill=GOLD)
    # wings
    for s in (-1, 1):
        for k in range(4):
            d.polygon([P(cx + s * 52, cy - 50 + k * 14), P(cx + s * (96 - k * 8), cy - 66 + k * 18), P(cx + s * 52, cy - 38 + k * 14)], fill=GOLD)
    return im.resize((256, 512), Image.LANCZOS)

def horde():
    IRON, IRON_D = (150, 140, 130, 255), (60, 50, 45, 255)
    im, d = base((40, 8, 8, 255), ((70, 14, 12, 255), (96, 30, 24, 255)), IRON, IRON_D)
    cx, cy = W / 2, H / 2
    # spiked iron ring
    for i in range(12):
        a = i / 12 * 2 * math.pi
        d.polygon([P(cx + math.cos(a - 0.16) * 52, cy + math.sin(a - 0.16) * 52), P(cx + math.cos(a) * 80, cy + math.sin(a) * 80), P(cx + math.cos(a + 0.16) * 52, cy + math.sin(a + 0.16) * 52)], fill=IRON, outline=IRON_D)
    d.ellipse((*P(cx - 56, cy - 56), *P(cx + 56, cy + 56)), fill=(20, 16, 16, 255), outline=IRON, width=6 * SS)
    # crossed axes
    def axe(sign):
        hx0, hy0, hx1, hy1 = cx - sign * 44, cy + 50, cx + sign * 40, cy - 50
        d.line((*P(hx0, hy0), *P(hx1, hy1)), fill=(110, 70, 40, 255), width=8 * SS)
        bx, by = hx1 - sign * 6, hy1 + 8
        d.polygon([P(bx, by - 18), P(bx + sign * 34, by - 30), P(bx + sign * 26, by + 4), P(bx + sign * 34, by + 30), P(bx, by + 16)], fill=(190, 185, 180, 255), outline=IRON_D)
    axe(1); axe(-1)
    # red war mark
    d.polygon([P(cx, cy - 26), P(cx + 16, cy), P(cx, cy + 30), P(cx - 16, cy)], fill=(200, 30, 30, 255), outline=(240, 200, 120, 255))
    return im.resize((256, 512), Image.LANCZOS)

out, prev = sys.argv[1], sys.argv[2]
for name, im in (("cardback_alliance", alliance()), ("cardback_horde", horde())):
    im.save(f"{out}/{name}.tga"); im.save(f"{prev}/{name}.png")
print("backs ok")

# Codex-made backs, if present, replace the drawn ones.
import os
src = os.environ.get("ART_SRC", "")
for name, file in (("cardback_alliance", "back_alliance.png"), ("cardback_horde", "back_horde.png")):
    path = os.path.join(src, file)
    if not src or not os.path.exists(path):
        continue
    art = Image.open(path).convert("RGBA")
    tw = art.height * W / H
    if tw <= art.width:
        x0 = (art.width - tw) / 2; art = art.crop((int(x0), 0, int(x0 + tw), art.height))
    else:
        th = art.width * H / W; y0 = (art.height - th) / 2; art = art.crop((0, int(y0), art.width, int(y0 + th)))
    art = art.resize((W * SS, H * SS), Image.LANCZOS)
    im = Image.new("RGBA", (256 * SS, 512 * SS), (0, 0, 0, 0))
    mask = Image.new("L", art.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((3 * SS, 3 * SS, (W - 3) * SS, (H - 3) * SS), radius=24 * SS, fill=255)
    im.paste(art, (0, 0), mask)
    ImageDraw.Draw(im).rounded_rectangle((3 * SS, 3 * SS, (W - 3) * SS, (H - 3) * SS), radius=24 * SS, outline=(150, 115, 45, 255), width=4 * SS)
    im = im.resize((256, 512), Image.LANCZOS)
    im.save(f"{out}/{name}.tga"); im.save(f"{prev}/{name}.png")
    print("codex back", name)
