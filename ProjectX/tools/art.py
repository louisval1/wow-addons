# Builds every picture in Media/ from the painted sources in art-source/anime.
#   python3 tools/art.py [step ...]     sprites cards gear scenes chrome (default: all)
# Then: python3 tools/blp.py Media && find Media -name '*.tga' ! -name icon.tga -delete
# Art that hasn't been painted yet becomes a plain stand-in and is listed.
import os, sys
import numpy as np
from PIL import Image, ImageChops, ImageDraw
from scipy import ndimage as nd

HERE = os.path.dirname(os.path.abspath(__file__))
SRC, OUT = os.path.join(HERE, "../art-source/anime"), os.path.join(HERE, "../Media")
CELL, FOOT, TALL = 512, 490, 400
HEROES = ["krugga", "selwyn", "tazji"]
FIGS = HEROES + ["gnoll", "spinner", "goblin", "wight", "hexer", "golem", "ogre", "skarn", "wyrm"]
# the enemies' heads in the first frame, in pixels of the painted cell: centre x, centre y and size of the round portrait
HEADS = {"gnoll": (128, 208, 140), "goblin": (146, 212, 135), "spinner": (140, 372, 150), "wight": (155, 128, 125), "hexer": (122, 208, 145),
         "golem": (122, 140, 125), "ogre": (174, 172, 130), "skarn": (204, 118, 185), "wyrm": (84, 226, 145)}

# wide frames were painted a little to the right to fit their cell: frame -> source pixels to move back
SLID = {"goblin": {6: 9}, "hexer": {6: 19}, "ogre": {5: 10}, "wyrm": {5: 1, 6: 4}}
# where the ground lies in each scene, brought to the same height in all fights
GROUND = {"bg-canyon": 765, "bg-keep": 765, "bg-boss": 765}


def source(name):
    path = f"{SRC}/{name}.png"
    if os.path.exists(path): return Image.open(path)
    print("not painted yet:", name)


def save(im, name):
    os.makedirs(OUT, exist_ok=True)
    im.save(os.path.join(OUT, name + ".tga"))


def unkey(im):
    """Green, cyan or magenta screen to alpha, with the spill taken out of the edges."""
    a = np.array(im.convert("RGB")).astype(np.int32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    corner = a[:12, :12].mean((0, 1))
    cyan = corner[1] > 128 and corner[2] > 128
    green = corner[1] > 128 and not cyan
    d = g - np.maximum(r, b) if green else np.minimum(g, b) - r if cyan else np.minimum(r, b) - g
    alpha = np.clip((150 - d) * 255 // 100, 0, 255)
    near = nd.binary_dilation(alpha < 255, iterations=6) & (d > 4)
    if green: a[..., 1] = np.where(near, np.maximum(r, b) + 4, g)
    elif cyan:
        a[..., 1] = np.where(near, np.minimum(g, r + 4 + np.maximum(g - b, 0) * .4), g)
        a[..., 2] = np.where(near, np.minimum(b, r + 4 + np.maximum(b - g, 0) * .4), b)
    else:
        a[..., 0] = np.where(near, np.minimum(r, g + 4 + np.maximum(r - b, 0) * .4), r)
        a[..., 2] = np.where(near, np.minimum(b, g + 4 + np.maximum(b - r, 0) * .4), b)
    return np.dstack([a.clip(0, 255), alpha]).astype(np.uint8)


def drop_specks(rgba):
    lab, n = nd.label(rgba[..., 3] > 40)
    if n > 1:
        size = nd.sum(rgba[..., 3] > 40, lab, range(1, n + 1))
        for i in np.where(size < 60)[0]:
            rgba[lab == i + 1, 3] = 0
    return rgba


def frames(name):
    im = source("anim-" + name)
    if not im:
        im = Image.new("RGBA", (300, 420))
        ImageDraw.Draw(im).rounded_rectangle([40, 0, 260, 419], 90, fill=(90, 100, 115, 255))
        return [im] * 8
    a = unkey(im)
    ch, cw = a.shape[0] // 2, a.shape[1] // 4
    return [Image.fromarray(drop_specks(a[r * ch:(r + 1) * ch, c * cw:(c + 1) * cw].copy())) for r in range(2) for c in range(4)]


def sprites():
    for name in FIGS:
        fr = frames(name)
        boxes = [f.getbbox() for f in fr]
        for i, dx in SLID.get(name, {}).items():
            fr[i] = ImageChops.offset(fr[i], -dx, 0) if boxes[i][0] >= dx else fr[i]
            boxes[i] = fr[i].getbbox()
        tall = boxes[0][3] - boxes[0][1]
        scale = TALL / tall
        mid = (boxes[0][0] + boxes[0][2]) / 2
        # shrink if any frame would leave its cell
        for f, bx in zip(fr, boxes):
            scale = min(scale, 250 / max(mid - bx[0], bx[2] - mid), 484 / (bx[3] - bx[1]))
        sheet = Image.new("RGBA", (CELL * 4, CELL * 2))
        for i, (f, bx) in enumerate(zip(fr, boxes)):
            g = f.crop(bx)
            g = g.resize((max(1, round(g.width * scale)), max(1, round(g.height * scale))), Image.LANCZOS)
            x = round(CELL / 2 + (bx[0] - mid) * scale)
            sheet.paste(g, (i % 4 * CELL + x, i // 4 * CELL + FOOT - g.height))
        save(sheet, "fig_" + name)
        print(name, "figure is", round(tall * scale), "of 512")
        s = fr[0].crop(boxes[0])
        fx, fy, size = .5, .15, .36
        r = s.height * size / 2
        cx, cy = s.width * fx, s.height * fy
        if name in HEADS: cx, cy, r = HEADS[name][0] - boxes[0][0], HEADS[name][1] - boxes[0][1], HEADS[name][2] / 2
        face = s.crop((int(cx - r), int(cy - r), int(cx + r), int(cy + r))).resize((256, 256), Image.LANCZOS)
        back = Image.new("RGBA", (256, 256), (92, 176, 236, 255) if name in HEROES else (128, 40, 74, 255))
        back.alpha_composite(face)
        save(coin(back, name not in HEROES), "face_" + name)


def coin(pic, foe=False):
    """A round picture with a metal ring, 128 px."""
    m = Image.new("L", (512, 512))
    ImageDraw.Draw(m).ellipse([30, 30, 481, 481], fill=255)
    big = Image.new("RGBA", (512, 512))
    big.paste(pic.resize((452, 452), Image.LANCZOS), (30, 30))
    big.putalpha(Image.composite(m, Image.new("L", (512, 512)), m))
    d = ImageDraw.Draw(big)
    d.ellipse([12, 12, 499, 499], outline=(18, 22, 48, 255), width=44)
    d.ellipse([20, 20, 491, 491], outline=(255, 92, 72, 255) if foe else (250, 246, 232, 255), width=26)
    return big.resize((128, 128), Image.LANCZOS)


def panels(im, cols, rows):
    """The painted panels of a sheet, found by the near-black gaps between them."""
    im = im.convert("RGB")
    lit = np.array(im).max(2) > 15

    def runs(share, n):
        lab, k = nd.label(share > .25)
        rs = sorted((r[0] for r in nd.find_objects(lab)), key=lambda r: r.start - r.stop)[:n]
        assert len(rs) == n, "expected %d panels, found %d" % (n, len(rs))
        return sorted((r.start + 5, r.stop - 5) for r in rs)
    ys, xs = runs(lit.mean(1), rows), runs(lit.mean(0), cols)
    return [im.crop((x0, y0, x1, y1)) for y0, y1 in ys for x0, x1 in xs]


def fit(im, w, h):
    k = max(w / im.width, h / im.height)
    im = im.resize((max(w, round(im.width * k)), max(h, round(im.height * k))), Image.LANCZOS)
    x, y = (im.width - w) // 2, (im.height - h) // 2
    return im.crop((x, y, x + w, y + h))


def blank(n, w, h): return [Image.new("RGB", (w, h), (50 + i * 9 % 60, 58, 72)) for i in range(n)]


def cards():
    # the order of W.CARD_ORDER in Widgets.lua
    atlas = Image.new("RGB", (2048, 2048))
    i = 0
    for sheet in ("w1", "w2", "m1", "m2", "r1", "r2"):
        im = source("cards-" + sheet)
        for pic in panels(im, 3, 2) if im else blank(6, 384, 256):
            atlas.paste(fit(pic, 384, 256), (i % 5 * 400, i // 5 * 256))
            i += 1
    save(atlas, "cards")


def gear():
    # the order of D.ITEM_ORDER in Data.lua, 8 to a row
    atlas = Image.new("RGB", (1024, 512))
    i = 0
    for sheet in ("gear-1", "gear-2"):
        im = source(sheet)
        for pic in panels(im, 4, 3) if im else blank(12, 128, 128):
            atlas.paste(fit(pic, 128, 128), (i % 8 * 128, i // 8 * 128))
            i += 1
    save(atlas, "gear")
    # round symbols: schools, guard, power, waiting, health, gold, forge, train
    im = source("icons-1")
    out = Image.new("RGBA", (512, 512))
    for i, pic in enumerate(panels(im, 4, 3) if im else blank(12, 128, 128)):
        out.paste(coin(fit(pic, 256, 256).convert("RGBA")), (i % 4 * 128, i // 4 * 128))
    save(out, "icons")


def scenes():
    for name, src in (("bg_canyon", "bg-canyon"), ("bg_keep", "bg-keep"), ("bg_boss", "bg-boss"), ("bg_camp", "bg-camp"), ("key", "key-iron")):
        im = source(src) or Image.new("RGB", (1536, 1024), (44, 50, 60))
        im = im.convert("RGB")
        g = GROUND.get(src, 750)
        if name != "key" and name != "bg_camp": # the feet stand on y 687; what is below the ground line is stretched to fit
            low = im.crop((0, g, im.width, im.height)).resize((im.width, im.height - 687), Image.LANCZOS)
            top = im.crop((0, max(0, g - 687), im.width, g))
            im = Image.new("RGB", im.size)
            im.paste(top, (0, 687 - top.height)); im.paste(low, (0, 687))
        save(im.resize((2048, 1024), Image.LANCZOS), name)


def metal(w, h, r, edge, fill0, fill1, tw, th, line=(236, 232, 220), dark=(18, 22, 48)):
    """A dark panel with an ivory rim, drawn at 2x and stored stretched to tw x th."""
    S = 2
    im = Image.new("RGBA", (w * S, h * S))
    g = np.linspace(0, 1, h * S)[:, None, None]
    body = (np.array(fill0) * (1 - g) + np.array(fill1) * g)
    body = Image.fromarray(np.broadcast_to(body, (h * S, w * S, 4)).astype(np.uint8).copy())
    m = Image.new("L", im.size)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, w * S - 1, h * S - 1], r * S, fill=255)
    im.paste(body, (0, 0), m)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, w * S - 1, h * S - 1], r * S, outline=dark + (255,), width=edge * S)
    for k in range((edge - 2) * S):
        t = abs(k / ((edge - 2) * S) - .35)
        c = tuple(int(v * (1.12 - .9 * t)) if v * (1.12 - .9 * t) < 255 else 255 for v in line)
        d.rounded_rectangle([S + k, S + k, w * S - 1 - S - k, h * S - 1 - S - k], max(1, r * S - S - k), outline=c + (255,))
    return im.resize((tw, th), Image.LANCZOS)


def soft(w, h, fn):
    y, x = np.mgrid[0:h, 0:w]
    r = np.hypot((x - (w - 1) / 2) / (w / 2), (y - (h - 1) / 2) / (h / 2))
    a = np.clip(fn(r, x, y), 0, 1)
    out = np.full((h, w, 4), 255, np.uint8)
    out[..., 3] = (a * 255).astype(np.uint8)
    return Image.fromarray(out)


def chrome():
    P0, P1 = (38, 58, 112, 238), (18, 26, 62, 238)
    save(metal(206, 286, 12, 5, (44, 66, 128, 255), (20, 28, 66, 255), 512, 512), "card")
    save(metal(300, 196, 14, 4, P0, P1, 512, 256), "panel")
    save(metal(900, 88, 14, 4, P0, P1, 1024, 128), "strip")
    save(metal(1460, 270, 14, 4, P0, P1, 1024, 256), "wide")
    save(metal(760, 620, 16, 5, (38, 58, 112, 246), (18, 26, 62, 246), 1024, 1024), "panel_big")
    save(metal(240, 56, 14, 4, (255, 104, 72, 255), (206, 38, 62, 255), 512, 128), "button")
    save(metal(240, 56, 14, 4, (96, 108, 140, 255), (64, 74, 106, 255), 512, 128, line=(170, 180, 204)), "button_dim")
    save(metal(40, 40, 10, 3, (66, 98, 178, 255), (34, 50, 106, 255), 128, 128), "button_small")
    save(metal(54, 54, 27, 4, (255, 190, 52, 255), (244, 104, 30, 255), 128, 128, line=(255, 250, 232)), "cost")
    # glows are white, tinted in game
    save(soft(256, 256, lambda r, x, y: np.clip(1 - r, 0, 1) ** 1.8), "glow")
    save(soft(512, 256, lambda r, x, y: np.clip(1 - r, 0, 1) ** 1.3 * (.75 + .25 * np.sin(x / 31 + np.sin(y / 23) * 2))), "fog")
    save(soft(256, 64, lambda r, x, y: np.clip(1.15 - r, 0, 1) ** 1.2), "shadow")
    save(soft(256, 256, lambda r, x, y: np.exp(-((r - .8) / .07) ** 2) + .25 * np.exp(-((r - .7) / .16) ** 2)), "ring")

    def star(r, x, y):
        th = np.arctan2(y - 127.5, x - 127.5)
        ray = np.abs(np.cos(th * 5)) ** 14 * .95 + np.abs(np.cos(th * 5 + 1.3)) ** 24 * .6
        return np.clip(1 - r, 0, 1) * ray * 1.6 + np.exp(-(r / .22) ** 2)
    save(soft(256, 256, star), "star")

    def slash(r, x, y):
        u, v = (x - 127.5) / 128, (y - 127.5) / 128
        d = v - .55 * u * u + .2
        return np.exp(-(d / (.05 * (1.05 - np.abs(u)) + 1e-3)) ** 2) * (np.abs(u) < .98)
    save(soft(256, 256, slash), "slash")
    # speed lines pointing at the middle, for heavy hits
    rng = np.random.default_rng(4)
    ang, wid, start = rng.uniform(-np.pi, np.pi, 70), rng.uniform(.008, .03, 70), rng.uniform(.35, .7, 70)

    def lines(r, x, y):
        th = np.arctan2(y - 255.5, x - 255.5)
        a = np.zeros_like(r)
        for t, w, s0 in zip(ang, wid, start):
            off = np.abs((th - t + np.pi) % (2 * np.pi) - np.pi)
            a = np.maximum(a, np.clip((w * (r - s0) * 2 - off) * 60, 0, 1))
        return a * np.clip((1.0 - r) * 6, 0, 1)
    save(soft(512, 512, lines), "lines")
    # vertical fade for the top and bottom of the stage
    f = np.zeros((128, 8, 4), np.uint8)
    f[..., 3] = (np.linspace(1, 0, 128)[:, None] ** .8 * 255).astype(np.uint8)
    save(Image.fromarray(f), "fade")
    bar = np.full((16, 64, 4), 255, np.uint8)
    bar[..., :3] = (255 * (.68 + .32 * np.sin(np.linspace(.35, 2.7, 16))))[:, None, None]
    save(Image.fromarray(bar), "bar")
    # the round badge for the minimap and the addon list: the axe
    im = source("gear-1")
    pic = panels(im, 4, 3)[0] if im else blank(1, 128, 128)[0]
    save(coin(fit(pic, 256, 256).convert("RGBA")), "logo")
    fit(pic, 64, 64).convert("RGBA").save(os.path.join(OUT, "icon.tga"))


if __name__ == "__main__":
    for step in sys.argv[1:] or ["sprites", "cards", "gear", "scenes", "chrome"]:
        globals()[step]()
