# Packs the Codex source art in art-source/ into the addon's textures in
# Media/ (power-of-two TGAs). Run tools/blp.py Media afterwards.
#   python3 tools/art.py
import os
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "art-source")
OUT = os.path.join(HERE, "..", "Media")

PETS = {"baby": "pet_baby", "child": "pet_child", "teen": "pet_teen", "oracle": "pet_adult_oracle",
        "warrior": "pet_adult_warrior", "chubby": "pet_adult_chubby", "bog": "pet_adult_bog",
        "rascal": "pet_adult_rascal", "secret": "pet_adult_secret"}
HEAD = {}


def load(name):
    return Image.open(os.path.join(SRC, name + ".png")).convert("RGBA")


def save(im, name):
    im.save(os.path.join(OUT, name + ".tga"))


def clean_alpha(im):
    # Colour under fully transparent pixels bleeds in when the game filters
    # the texture; make it the average edge colour instead of black/magenta.
    px = im.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                px[x, y] = (40, 90, 80, 0)
    return im


def is_skin(r, g, b, a):
    # Everything opaque that isn't the orange/red/gold/pink crest.
    if a < 160:
        return False
    if r > g + 35 and r > b + 25:
        return False
    if r > 170 and g > 120 and b < 90:   # gold crest tips
        return False
    return True


def head_of(cell):
    """Top of the head (below the crest) in a 256 x 256 cell, as fractions:
    x centre, y from the top, and head width."""
    px = cell.load()
    w, h = cell.size
    rows = {}
    for y in range(h):
        xs = [x for x in range(w) if is_skin(*px[x, y])]
        if len(xs) >= 6:
            rows[y] = xs
    if not rows:
        return (0.5, 0.3, 0.3)
    ys = sorted(rows)
    # The head top: the first row wide enough to be head, not slime drips or
    # crest specks, then a few rows up while it stays solid.
    top = ys[0]
    for y in ys:
        if len(rows[y]) >= 34 and all(len(rows.get(y + k, [])) >= 34 for k in range(1, 6)):
            top = y
            break
    for _ in range(10):
        if len(rows.get(top - 1, [])) >= 14:
            top -= 1
        else:
            break
    band = [x for y in range(top, min(h, top + 22)) for x in rows.get(y, [])]
    lo, hi = min(band), max(band)
    probe = rows.get(min(top + 18, h - 1)) or band
    width = max(probe) - min(probe)
    return ((lo + hi) / 2 / w, top / h, max(width, 30) / w)


def pack(src, name, key, base):
    sheet = Image.new("RGBA", (1024, 512), (0, 0, 0, 0))
    for i in range(8):
        col, row = i % 4, i // 4
        cell = src.crop((col * 384, row * 512, (col + 1) * 384, (row + 1) * 512))
        cell = cell.resize((192, 256), Image.LANCZOS)
        sheet.paste(cell, (col * 256 + 32, row * 256))
        HEAD.setdefault(key, [None] * 16)[base + i] = head_of(sheet.crop((col * 256, row * 256, col * 256 + 256, row * 256 + 256)))
    save(sheet, name)


def skin_layer(sheet, hue_min=62):
    """Greyscale copy of only the scaly skin (greens, teals, olives), for the
    colour variants: the game tints it with SetVertexColor and lays it over
    the normal frame. Crest, eyes, mouth, belly and props stay out."""
    import numpy as np
    a = np.asarray(sheet, np.float32) / 255
    r, g, b, al = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
    mx, mn = a[..., :3].max(-1), a[..., :3].min(-1)
    sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
    hue = np.zeros_like(mx)
    d = np.maximum(mx - mn, 1e-6)
    hue = np.where(mx == r, ((g - b) / d) % 6, hue)
    hue = np.where(mx == g, (b - r) / d + 2, hue)
    hue = np.where(mx == b, (r - g) / d + 4, hue)
    hue = hue * 60
    skin = (hue >= hue_min) & (hue <= 200) & (sat > 0.16) & (mx > 0.12)
    # soften the mask edge a little so tinted skin blends into the outline
    m = skin.astype(np.float32)
    m = (m + np.roll(m, 1, 0) + np.roll(m, -1, 0) + np.roll(m, 1, 1) + np.roll(m, -1, 1)) / 5
    m = np.where(skin, 1.0, m * 0.6)
    lum = 0.3 * r + 0.59 * g + 0.11 * b
    lum = np.clip(lum / 0.62, 0, 1) ** 0.8          # skin mid-tones near 0.8
    out = np.zeros(a.shape, np.float32)
    out[..., 0] = out[..., 1] = out[..., 2] = lum
    out[..., 3] = m * al
    return Image.fromarray((out * 255).clip(0, 255).astype("uint8"), "RGBA")


def pets():
    for key, name in PETS.items():
        pack(load(name), "pet_" + key, key, 0)
        pack(load(name + "_b"), "pet_" + key + "_b", key, 8)
        for suffix in ("", "_b"):
            sheet = Image.open(os.path.join(OUT, "pet_" + key + suffix + ".tga")).convert("RGBA")
            skin = skin_layer(sheet, 44 if key == "bog" else 62)
            # tinted overlays look the same at half size and halve the download
            save(skin.resize((512, 256), Image.LANCZOS), "pet_" + key + suffix + "_skin")
            # Codex markings (patterns.png): stars + stripes, and swirls + veins
            save(marks_layer(skin, (1, 4)).resize((512, 256), Image.LANCZOS), "pet_" + key + suffix + "_marks")
            save(marks_layer(skin, (2, 3)).resize((512, 256), Image.LANCZOS), "pet_" + key + suffix + "_marks2")


PATTERN_TILE = 170   # px of one pattern tile on the 1024 x 512 pet sheet


def marks_layer(skin, cells):
    """Codex's tileable patterns (patterns.png, 2 x 2 of 512, white with the
    pattern in alpha) laid over the skin only; tinted in game."""
    import numpy as np
    w, h = skin.size
    src = load("patterns")
    pat = np.zeros((h, w), np.float32)
    for c in cells:
        i = c - 1
        tile = src.crop(((i % 2) * 512, (i // 2) * 512, (i % 2) * 512 + 512, (i // 2) * 512 + 512))
        tile = np.asarray(tile.resize((PATTERN_TILE, PATTERN_TILE), Image.LANCZOS), np.float32)[..., 3] / 255
        reps = (h // PATTERN_TILE + 1, w // PATTERN_TILE + 1)
        pat = np.maximum(pat, np.tile(tile, reps)[:h, :w])
    a = np.asarray(skin, np.float32)[..., 3] / 255
    out = np.zeros((h, w, 4), np.float32)
    out[..., 0] = out[..., 1] = out[..., 2] = 1
    out[..., 3] = pat * a
    return Image.fromarray((out * 255).clip(0, 255).astype("uint8"), "RGBA")


def anchors():
    lines = ["-- Generated by tools/art.py: head positions for hats.",
             "-- Per sheet, 16 poses (8 main, 8 from the _b sheet): {x, y, width} as cell fractions.",
             "local ADDON, ns = ...", "ns.HEAD = {"]
    for key in PETS:
        cells = ", ".join("{%.3f, %.3f, %.3f}" % h for h in HEAD[key])
        lines.append("    %s = {%s}," % (key, cells))
    lines.append("}")
    with open(os.path.join(HERE, "..", "Anchors.lua"), "w") as f:
        f.write("\n".join(lines) + "\n")


def hats():
    save(load("hats"), "hats")
    save(load("icons2").resize((512, 512), Image.LANCZOS), "icons2")


# The name plate on the shell is an arch. Its inner face runs from about
# x 280 to 750; the middle line of the face is MID_Y at the centre and
# sinks by SAG at the ends (u = -1..1 across the plate).
PLATE_X0, PLATE_X1, MID_Y, SAG = 280, 750, 194, 24
LETTERS = (24, 185, 1512, 485)   # the word in logo.png, without the murloc
PEEK = (60, 27, 335, 232)        # the little murloc peeking over the T


ARC_R = 700            # radius of the plate's arch, in device px


def bend_onto(shell, word, cx, mid_y):
    """Wrap word around a circle (radius ARC_R, centre below the plate) so the
    letters follow the arch and lean with it, like lettering on the plate."""
    import numpy as np
    src = np.asarray(word, np.float32)
    h, w = src.shape[:2]
    cy = mid_y + ARC_R
    half = w / 2 / ARC_R                     # angle covered on each side
    x0 = int(cx - ARC_R * np.sin(half)) - 4
    x1 = int(cx + ARC_R * np.sin(half)) + 4
    y0 = int(mid_y - h / 2) - 4
    y1 = int(cy - (ARC_R - h / 2) * np.cos(half)) + 4
    Y, X = np.mgrid[y0:y1, x0:x1].astype(np.float32) + 0.5
    dx, dy = X - cx, cy - Y
    u = ARC_R * np.arctan2(dx, dy) + w / 2 - 0.5
    v = (ARC_R - np.hypot(dx, dy)) + h / 2 - 0.5
    ok = (u >= 0) & (u <= w - 1) & (v >= 0) & (v <= h - 1)
    u, v = np.clip(u, 0, w - 1.001), np.clip(v, 0, h - 1.001)
    iu, iv = u.astype(int), v.astype(int)
    fu, fv = (u - iu)[..., None], (v - iv)[..., None]
    pix = (src[iv, iu] * (1 - fu) * (1 - fv) + src[iv, iu + 1] * fu * (1 - fv)
           + src[iv + 1, iu] * (1 - fu) * fv + src[iv + 1, iu + 1] * fu * fv)
    pix[~ok] = 0
    shell.alpha_composite(Image.fromarray(pix.clip(0, 255).astype("uint8"), "RGBA"), (x0, y0))


def on_arc(cx, mid_y, along, above):
    """Point on the arch: along = arc length from the centre, above = height
    over the middle line. Returns (x, y, angle in degrees)."""
    import math
    t = along / ARC_R
    r = ARC_R + above
    return cx + r * math.sin(t), mid_y + ARC_R - r * math.cos(t), math.degrees(t)


def logo_on(shell):
    # The word, wrapped around the plate's arch and centred in its face.
    # Rerun this if the logo art changes (the name is still temporary).
    src = load("logo")
    word = src.crop(LETTERS)
    width = 390
    height = round(word.size[1] * width / word.size[0])
    word = word.resize((width, height), Image.LANCZOS)
    cx = (PLATE_X0 + PLATE_X1) / 2
    bend_onto(shell, word, cx, MID_Y)
    # The murloc keeps peeking over the T, tilted with the arch.
    peek = src.crop(PEEK)
    # Below the top of the T keep only the fingers: the T itself comes from
    # the bent word, so a straight copy here would show twice.
    px = peek.load()
    for yy in range(196 - PEEK[1], peek.size[1]):
        for xx in range(peek.size[0]):
            r, g, b, a = px[xx, yy]
            finger = g > r + 8 and g >= b and r > 40
            if not finger:
                px[xx, yy] = (r, g, b, 0)
    pw = 70
    peek = peek.resize((pw, round(peek.size[1] * pw / peek.size[0])), Image.LANCZOS)
    x, y, deg = on_arc(cx, MID_Y, -width / 2 + 4 + pw / 2, height / 2 - 22)
    peek = peek.rotate(deg, resample=Image.BICUBIC, expand=True)
    shell.alpha_composite(peek, (int(x - peek.size[0] / 2), int(y - peek.size[1] * 0.90)))


# The status window painted where the toy's three pearl buttons were:
# a dark glass panel in a gold rim, between the gold swirls.
STATUS = (282, 1182, 742, 1370)   # left, top, right, bottom in device px


def status_plate(shell):
    import numpy as np
    l, t, r, b = STATUS
    w, h = r - l, b - t
    rad, rim = 34, 9
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32) + 0.5
    # signed distance to a rounded rectangle (negative inside)
    qx = np.abs(xx - w / 2) - (w / 2 - rad)
    qy = np.abs(yy - h / 2) - (h / 2 - rad)
    d = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - rad
    out = np.zeros((h, w, 4), np.float32)
    # gold rim: bright top, darker bottom, with a dark outline either side
    v = yy / h
    gold = np.stack([255 - 40 * v, 215 - 60 * v, 110 - 60 * v], -1)
    ring = (d > -rim) & (d <= 0)
    shade = 1.08 - 0.3 * np.abs((d + rim / 2) / (rim / 2))   # rounded bevel
    out[ring, :3] = (gold * shade[..., None])[ring]
    out[ring, 3] = 255
    edge = (d > -rim - 2.5) & (d <= -rim)
    out[edge] = (40, 28, 8, 255)
    outer = (d > 0) & (d <= 2.5)
    out[outer] = (60, 40, 10, 230)
    # glass: deep sea blue, lighter at the top, with a soft diagonal shine
    inside = d <= -rim - 2.5
    glass = np.stack([10 + 18 * (1 - v), 34 + 34 * (1 - v), 52 + 40 * (1 - v)], -1)
    shine = np.clip(1 - np.abs((xx * 0.35 + yy) - h * 0.55) / 22, 0, 1) * 18 * (yy < h * 0.6)
    glass = glass + shine[..., None]
    out[inside, :3] = glass[inside]
    out[inside, 3] = 255
    # anti-alias the outside edge
    aa = np.clip(-d + 2.5, 0, 1)
    out[..., 3] *= np.where(d > 0, aa, 1)
    panel = Image.fromarray(out.clip(0, 255).astype("uint8"), "RGBA")
    shell.alpha_composite(panel, (l, t))


def device():
    # Codex's device art has the status window painted in; status_plate() is
    # kept as a fallback for shells without one. Skins share the same layout.
    for name in ("device", "device_coral", "device_deep", "device_gold"):
        src = load(name)
        logo_on(src)
        im = Image.new("RGBA", (1024, 2048), (0, 0, 0, 0))
        im.paste(src, (0, 0))
        save(im, name)


def backgrounds():
    for key in ("shore", "reef", "lagoon", "hut", "westfall", "stranglethorn", "darkshore", "tanaris",
                "dunmorogh", "barrens", "inn", "winterveil", "hallowsend",
                "elwynn", "duskwood", "ashenvale", "durotar", "ungoro", "wetlands"):
        src = Image.open(os.path.join(SRC, "bg_" + key + ".png")).convert("RGB").resize((1024, 768), Image.LANCZOS)
        im = Image.new("RGB", (1024, 1024), (0, 0, 0))
        im.paste(src, (0, 0))
        save(im, "bg_" + key)


def sheets():
    for name in ("icons", "items"):
        save(load(name).resize((512, 512), Image.LANCZOS), name)
    # dev6 sheets from Codex: coloured eggs, effects, holiday foods
    save(load("eggs").resize((512, 512), Image.LANCZOS), "eggs")
    save(load("fx").resize((512, 512), Image.LANCZOS), "fx2")
    save(load("items2").resize((512, 512), Image.LANCZOS), "items2")
    # dev11: Codex furniture, mailbox gifts, menu icons and treasure cards
    save(load("furniture").resize((512, 512), Image.LANCZOS), "furniture")
    save(load("icons3").resize((512, 512), Image.LANCZOS), "icons3")
    g = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    g.paste(load("gifts"), (0, 0))
    save(g.resize((512, 512), Image.LANCZOS), "gifts")
    t = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    t.paste(load("treasure").resize((1024, 683), Image.LANCZOS), (0, 0))
    save(t, "treasure")
    # dev9: the home button (one icon)
    save(clean_alpha(load("home").resize((64, 64), Image.LANCZOS)), "home")
    # dev7: treasure hunt and mailbox gifts, and the diary scrapbook
    save(load("items3").resize((512, 512), Image.LANCZOS), "items3")
    diary = Image.new("RGB", (1024, 1024), (0, 0, 0))
    diary.paste(load("diary").convert("RGB").resize((1024, 768), Image.LANCZOS), (0, 0))
    save(diary, "diary")
    # Skin layer for the egg cells (9-11), so eggs take the variant colours.
    items = load("items").resize((512, 512), Image.LANCZOS)
    sk = skin_layer(items)
    out = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    for i in (8, 9, 10):
        box = ((i % 4) * 128, (i // 4) * 128, (i % 4 + 1) * 128, (i // 4 + 1) * 128)
        out.paste(sk.crop(box), box[:2])
    save(out, "egg_skin")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    pets(); anchors(); hats(); device(); backgrounds(); sheets()
    print("art packed")
