# Original stylised court-card portraits for four fantasy races.
import sys, math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

W, H = 400, 560   # supersampled portrait window (5:7)

def lerp(a, b, t): return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))
def shade(c, f): return tuple(max(0, min(255, int(v * f))) for v in c[:3]) + ((c[3],) if len(c) == 4 else ())

RACES = {
    # skin, skin shadow, hair, eyes, background top/bottom, cloth
    "ORC":      dict(skin=(108, 150, 62), hair=(28, 24, 22), eye=(200, 40, 20), bg=((150, 40, 30), (50, 14, 10)), cloth=(110, 30, 25), metal=(120, 110, 100), trim=(190, 150, 70)),
    "NIGHTELF": dict(skin=(150, 120, 190), hair=(60, 150, 140), eye=(235, 245, 255), bg=((40, 40, 110), (10, 10, 40)), cloth=(60, 40, 110), metal=(170, 170, 200), trim=(200, 200, 230)),
    "DWARF":    dict(skin=(232, 180, 140), hair=(170, 80, 30), eye=(60, 90, 140), bg=((200, 110, 40), (70, 30, 10)), cloth=(40, 70, 130), metal=(150, 150, 160), trim=(220, 180, 70)),
    "TROLL":    dict(skin=(80, 150, 170), hair=(200, 50, 40), eye=(250, 200, 60), bg=((30, 120, 100), (8, 40, 34)), cloth=(150, 90, 40), metal=(160, 120, 80), trim=(230, 200, 120)),
}

def background(race):
    r = RACES[race]
    top, bot = r["bg"]
    arr = np.zeros((H, W, 4), np.uint8)
    for y in range(H):
        arr[y, :, :3] = lerp(top, bot, y / H)
    arr[..., 3] = 255
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    if race == "NIGHTELF":   # moon and stars
        d.ellipse((260, 40, 350, 130), fill=(230, 235, 255, 255)); d.ellipse((285, 30, 375, 120), fill=top + (255,))
        for x, y in [(60, 60), (120, 30), (200, 90), (330, 200), (40, 180), (90, 120)]:
            d.ellipse((x - 3, y - 3, x + 3, y + 3), fill=(255, 255, 255, 220))
    elif race == "DWARF":    # forge glow + mountain
        glow = Image.new("RGBA", (W, H), (0, 0, 0, 0)); gd = ImageDraw.Draw(glow)
        gd.ellipse((60, 260, 340, 560), fill=(255, 190, 80, 150)); glow = glow.filter(ImageFilter.GaussianBlur(40))
        im.alpha_composite(glow)
        d.polygon([(0, 260), (80, 150), (150, 230), (230, 110), (320, 220), (400, 160), (400, 300), (0, 300)], fill=shade(top, 0.6) + (255,))
    elif race == "ORC":      # banner stripes
        for i in range(-4, 8):
            d.polygon([(i * 80, 0), (i * 80 + 40, 0), (i * 80 + 240, H), (i * 80 + 200, H)], fill=shade(top, 0.85) + (255,))
    elif race == "TROLL":    # jungle leaves
        for (x, y, a) in [(30, 120, 30), (370, 90, -30), (60, 300, 60), (350, 320, -60), (200, 40, 0)]:
            leaf = Image.new("RGBA", (160, 60), (0, 0, 0, 0))
            ImageDraw.Draw(leaf).ellipse((0, 0, 160, 60), fill=shade(top, 1.3) + (255,))
            leaf = leaf.rotate(a, expand=True)
            im.alpha_composite(leaf, (x - leaf.width // 2, y - leaf.height // 2))
    return im

def ellipse(d, cx, cy, rx, ry, **kw): d.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), **kw)

def portrait(race, rank):
    r = RACES[race]
    female = rank == "Q"
    im = background(race)
    d = ImageDraw.Draw(im)
    skin = r["skin"]; sk_d = shade(skin, 0.78); sk_l = shade(skin, 1.12)
    hair = r["hair"]; cloth = r["cloth"]; trim = r["trim"]; metal = r["metal"]
    cx = W // 2
    # head geometry per race
    headY = 250
    hw, hh = {"ORC": (100, 115), "NIGHTELF": (78, 108), "DWARF": (92, 100), "TROLL": (80, 118)}[race]
    if female: hw, hh = int(hw * 0.9), int(hh * 0.95)
    if race == "DWARF": headY = 270

    # long hair behind (women, night elves, trolls)
    if female or race == "NIGHTELF":
        d.rounded_rectangle((cx - hw - 34, headY - hh + 10, cx + hw + 34, headY + hh + 150), radius=80, fill=hair)
    # shoulders / armour
    sh_y = headY + hh + 40
    d.pieslice((cx - 230, sh_y - 40, cx + 230, sh_y + 380), 180, 360, fill=cloth)
    if rank == "J":   # pauldrons
        ellipse(d, cx - 150, sh_y + 40, 70, 50, fill=metal, outline=shade(metal, 0.6), width=6)
        ellipse(d, cx + 150, sh_y + 40, 70, 50, fill=metal, outline=shade(metal, 0.6), width=6)
        for sx in (-150, 150):
            for k in (-30, 0, 30):
                ellipse(d, cx + sx + k, sh_y + 30, 6, 6, fill=shade(metal, 1.3))
    else:             # royal mantle with trim
        d.pieslice((cx - 230, sh_y - 40, cx + 230, sh_y + 380), 180, 360, outline=trim, width=12)
        d.polygon([(cx - 60, sh_y - 10), (cx + 60, sh_y - 10), (cx, sh_y + 110)], fill=shade(cloth, 1.35))
        if not female:
            ellipse(d, cx, sh_y + 50, 22, 22, fill=trim)
        else:
            d.line((cx - 70, sh_y + 10, cx, sh_y + 70, cx + 70, sh_y + 10), fill=trim, width=6, joint="curve")
            ellipse(d, cx, sh_y + 72, 14, 18, fill=(220, 40, 60) if race != "NIGHTELF" else (120, 220, 255))
    # neck
    nw = hw * 0.55 if race != "ORC" else hw * 0.8
    d.rectangle((cx - nw, headY + hh * 0.4, cx + nw, sh_y + 10), fill=sk_d)

    # ears
    if race in ("NIGHTELF", "TROLL"):
        L = 150 if race == "NIGHTELF" else 110
        rise = 70 if race == "NIGHTELF" else 20
        for s in (-1, 1):
            d.polygon([(cx + s * (hw - 10), headY - 20), (cx + s * (hw + L), headY - 20 - rise), (cx + s * (hw - 5), headY + 30)], fill=sk_d)
            d.polygon([(cx + s * (hw - 5), headY - 12), (cx + s * (hw + L - 30), headY - 16 - rise * 0.85), (cx + s * (hw - 2), headY + 14)], fill=shade(skin, 0.65))
    else:
        for s in (-1, 1):
            ellipse(d, cx + s * hw, headY + 5, 22, 32, fill=sk_d)
            if race == "ORC":   # small pointed tip
                d.polygon([(cx + s * (hw + 5), headY - 20), (cx + s * (hw + 30), headY - 45), (cx + s * (hw + 15), headY + 5)], fill=sk_d)

    # head
    if race == "ORC" and not female:
        d.rounded_rectangle((cx - hw, headY - hh, cx + hw, headY + hh), radius=70, fill=skin)
    else:
        ellipse(d, cx, headY, hw, hh, fill=skin)
    # cheek shading
    ellipse(d, cx - hw * 0.55, headY + hh * 0.3, hw * 0.3, hh * 0.18, fill=sk_l)
    # brow (orcs/trolls heavy)
    browY = headY - hh * 0.22
    heavy = race in ("ORC", "TROLL", "DWARF") and not female
    bw = 12 if heavy else 7
    bc = shade(skin, 0.55) if race != "DWARF" else hair
    for s in (-1, 1):
        d.line((cx + s * 12, browY + (8 if heavy else 2), cx + s * hw * 0.62, browY - (6 if heavy else 10)), fill=bc, width=bw)
    # eyes
    eyeY = headY - hh * 0.08
    for s in (-1, 1):
        ex = cx + s * hw * 0.38
        if race == "NIGHTELF":
            d.polygon([(ex - 22, eyeY), (ex + 22, eyeY - 6 * s * 0 - 4), (ex, eyeY + 10)], fill=r["eye"])
            glow = Image.new("RGBA", (W, H), (0, 0, 0, 0)); ImageDraw.Draw(glow).ellipse((ex - 26, eyeY - 18, ex + 26, eyeY + 20), fill=(200, 230, 255, 120))
            im.alpha_composite(glow.filter(ImageFilter.GaussianBlur(8))); d = ImageDraw.Draw(im)
            d.polygon([(ex - 22, eyeY), (ex + 22, eyeY - 4), (ex, eyeY + 10)], fill=(245, 250, 255))
        else:
            ellipse(d, ex, eyeY, 18, 10, fill=(245, 240, 230))
            ellipse(d, ex, eyeY, 8, 9, fill=r["eye"])
            ellipse(d, ex, eyeY, 3, 4, fill=(10, 10, 10))
        if female:
            d.line((ex - 20, eyeY - 6, ex + 20, eyeY - 10), fill=(30, 20, 20), width=5)
    # nose
    if race == "TROLL":
        d.polygon([(cx - 6, eyeY), (cx - 26, headY + hh * 0.35), (cx + 26, headY + hh * 0.35), (cx + 6, eyeY)], fill=sk_d)
    elif race == "ORC" and not female:
        ellipse(d, cx, headY + hh * 0.25, 26, 18, fill=sk_d)
        ellipse(d, cx - 10, headY + hh * 0.28, 6, 5, fill=shade(skin, 0.4)); ellipse(d, cx + 10, headY + hh * 0.28, 6, 5, fill=shade(skin, 0.4))
    else:
        d.line((cx, eyeY + 10, cx - 8, headY + hh * 0.28, cx + 6, headY + hh * 0.3), fill=sk_d, width=6, joint="curve")
    # mouth
    mY = headY + hh * 0.52
    if female:
        ellipse(d, cx, mY, 20, 8, fill=(170, 50, 70) if race != "NIGHTELF" else (110, 60, 140))
    else:
        d.line((cx - 26, mY, cx + 26, mY), fill=shade(skin, 0.45), width=6)
    # tusks
    if race == "ORC":
        for s in (-1, 1):
            d.polygon([(cx + s * 20, mY + 4), (cx + s * 34, mY - (34 if not female else 18)), (cx + s * 40, mY + 4)], fill=(245, 240, 220))
    if race == "TROLL":
        for s in (-1, 1):
            d.polygon([(cx + s * 28, mY + 6), (cx + s * 80, mY - (90 if not female else 50)), (cx + s * 44, mY + 10)], fill=(245, 240, 220), outline=(180, 170, 150), width=3)

    # hair / beard
    if race == "DWARF" and not female:
        d.polygon([(cx - hw - 10, headY + 10), (cx + hw + 10, headY + 10), (cx + hw * 0.8, headY + hh + 120), (cx, headY + hh + 170), (cx - hw * 0.8, headY + hh + 120)], fill=hair)
        ellipse(d, cx, mY - 6, 40, 14, fill=shade(hair, 0.8))   # moustache
        d.line((cx - 14, mY + 6, cx + 14, mY + 6), fill=shade(skin, 0.45), width=5)
        for s in (-1, 1):   # braids
            d.line((cx + s * 40, headY + hh + 60, cx + s * 36, headY + hh + 170), fill=shade(hair, 0.75), width=18)
            ellipse(d, cx + s * 36, headY + hh + 172, 12, 10, fill=trim)
    if race == "ORC" and rank == "K":
        d.polygon([(cx - 60, mY + 14), (cx + 60, mY + 14), (cx, mY + 110)], fill=hair)  # war-chief beard
    if race == "TROLL":
        d.polygon([(cx - 26, headY - hh - 6), (cx - 10, headY - hh - 120), (cx + 10, headY - hh - 140), (cx + 26, headY - hh - 6)], fill=hair)   # mohawk
    if race == "ORC":
        if female:
            ellipse(d, cx, headY - hh + 10, hw + 6, 40, fill=hair)
        else:
            ellipse(d, cx, headY - hh - 18, 26, 26, fill=hair)   # top knot
            d.rectangle((cx - 10, headY - hh - 10, cx + 10, headY - hh + 10), fill=trim)
    if race == "NIGHTELF":
        d.chord((cx - hw - 10, headY - hh - 20, cx + hw + 10, headY + 10), 180, 360, fill=hair)
    if race == "DWARF" and female:
        d.chord((cx - hw - 10, headY - hh - 14, cx + hw + 10, headY + 20), 180, 360, fill=hair)
        for s in (-1, 1):
            d.line((cx + s * (hw + 6), headY, cx + s * (hw + 10), headY + hh + 90), fill=hair, width=26)
    if race == "TROLL" and female:
        for s in (-1, 1):
            d.line((cx + s * (hw - 4), headY - 40, cx + s * (hw + 6), headY + hh + 70), fill=hair, width=22)
    # war paint / markings
    if race == "NIGHTELF":
        for s in (-1, 1):
            d.line((cx + s * hw * 0.38, eyeY + 14, cx + s * hw * 0.3, headY + hh * 0.5), fill=(60, 30, 100), width=6)
    if race == "TROLL" and not female:
        for k in (-1, 0, 1):
            d.line((cx - hw * 0.5 + k * 0, eyeY + 20 + k * 14, cx - hw * 0.2, eyeY + 22 + k * 14), fill=(240, 240, 240), width=4)

    # headwear
    top = headY - hh
    if rank == "K":
        crownC = (235, 190, 60)
        base_y = top + (20 if race != "TROLL" else 10)
        pts = [(cx - hw * 0.85, base_y)]
        n = 5
        for i in range(n + 1):
            x = cx - hw * 0.85 + i * (hw * 1.7 / n)
            pts += [(x, base_y - (70 if i % 2 == 0 else 40))] if i in (0, n) else [(x - hw * 0.17, base_y - 30), (x, base_y - (75 if i % 2 == 0 else 55))]
        pts += [(cx + hw * 0.85, base_y)]
        d.polygon(pts, fill=crownC, outline=(150, 110, 30), width=4)
        d.rectangle((cx - hw * 0.85, base_y - 16, cx + hw * 0.85, base_y + 6), fill=shade(crownC, 0.85))
        for k in (-1, 0, 1):
            ellipse(d, cx + k * hw * 0.5, base_y - 5, 9, 9, fill=[(200, 30, 40), (40, 120, 220), (30, 170, 80)][k + 1])
    elif rank == "Q":
        ty = top + 24
        d.arc((cx - hw * 0.9, ty - 40, cx + hw * 0.9, ty + 50), 200, 340, fill=(220, 220, 235), width=10)
        d.polygon([(cx - 16, ty - 26), (cx, ty - 62), (cx + 16, ty - 26)], fill=(220, 220, 235))
        ellipse(d, cx, ty - 30, 10, 12, fill=(120, 220, 255) if race in ("NIGHTELF", "TROLL") else (220, 40, 70))
    elif rank == "J":
        # helmet band / hood depending on race
        if race == "DWARF":
            d.chord((cx - hw - 14, top - 30, cx + hw + 14, headY + 10), 180, 360, fill=metal, outline=shade(metal, 0.6), width=6)
            for s in (-1, 1):
                d.polygon([(cx + s * (hw - 10), top + 30), (cx + s * (hw + 70), top - 60), (cx + s * (hw + 20), top + 50)], fill=(240, 235, 215))  # horns
            d.rectangle((cx - 8, top - 26, cx + 8, eyeY - 10), fill=shade(metal, 0.7))  # nose guard
        elif race == "ORC":
            d.rectangle((cx - hw, top + 40, cx + hw, top + 62), fill=(150, 30, 25))   # headband
            d.polygon([(cx + hw - 10, top + 40), (cx + hw + 60, top + 90), (cx + hw + 30, top + 100), (cx + hw - 10, top + 62)], fill=(150, 30, 25))
        elif race == "NIGHTELF":
            d.chord((cx - hw - 30, top - 40, cx + hw + 30, headY + 60), 180, 360, fill=(40, 90, 60))   # leaf hood
            d.polygon([(cx - hw - 30, headY + 10), (cx - hw - 50, headY + 140), (cx - hw + 10, headY + 40)], fill=(40, 90, 60))
            d.polygon([(cx + hw + 30, headY + 10), (cx + hw + 50, headY + 140), (cx + hw - 10, headY + 40)], fill=(40, 90, 60))
        elif race == "TROLL":
            d.polygon([(cx - hw - 10, top + 40), (cx, top - 30), (cx + hw + 10, top + 40)], fill=(180, 140, 90), outline=(110, 80, 40), width=5)  # bone mask band
            for k in (-2, -1, 0, 1, 2):
                d.polygon([(cx + k * 30 - 8, top + 30), (cx + k * 30, top - 10 + abs(k) * 12), (cx + k * 30 + 8, top + 30)], fill=(245, 240, 220))
        # weapon over the shoulder
        wx = cx + 150
        d.line((wx - 40, H, wx + 60, sh_y - 200), fill=(110, 70, 40), width=16)
        if race in ("ORC", "DWARF"):
            d.polygon([(wx + 30, sh_y - 230), (wx + 120, sh_y - 260), (wx + 110, sh_y - 150), (wx + 50, sh_y - 170)], fill=metal, outline=shade(metal, 0.6), width=5)
        else:
            d.polygon([(wx + 50, sh_y - 200), (wx + 80, sh_y - 290), (wx + 75, sh_y - 190)], fill=metal)
    return im

def window(race, rank, w, h):
    im = portrait(race, rank)
    return im.resize((w, h), Image.LANCZOS)

if __name__ == "__main__":
    sheet = Image.new("RGBA", (4 * 210 + 10, 3 * 290 + 10), (30, 30, 34, 255))
    for i, race in enumerate(["NIGHTELF", "DWARF", "ORC", "TROLL"]):
        for j, rank in enumerate("KQJ"):
            sheet.alpha_composite(window(race, rank, 200, 280), (10 + i * 210, 10 + j * 290))
    sheet.save(sys.argv[1])
