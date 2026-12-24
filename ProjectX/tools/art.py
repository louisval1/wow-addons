# Builds every picture in Media/ from the painted sources.
#   python3 tools/art.py [name ...]     sprites cards scenes chrome (default: all)
# Then: python3 tools/blp.py Media && find Media -name '*.tga' ! -name icon.tga -delete
# A figure uses art-source/proto/anim-<id>.png when it exists; until then its
# eight frames are one still from the concept sheet.
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as nd

HERE = os.path.dirname(os.path.abspath(__file__))
SRC, OUT = os.path.join(HERE, "../art-source"), os.path.join(HERE, "../Media")
CELL, FOOT, TALL = 512, 490, 400
FIGS = ["brakka", "zefti", "ilvane", "wickling", "fogjaw", "tollkeeper", "regent"]
STILLS = {"heroes-a": ["brakka", "zefti", "ilvane"], "enemies": ["wickling", "fogjaw", "tollkeeper", "regent"]}
FACES = {"brakka": (.60, .17, .30), "zefti": (.52, .17, .36), "ilvane": (.52, .11, .24), "wickling": (.42, .38, .5),
         "fogjaw": (.42, .33, .6), "tollkeeper": (.32, .14, .3), "regent": (.30, .25, .3)}


def save(im, name):
    os.makedirs(OUT, exist_ok=True)
    im.save(os.path.join(OUT, name + ".tga"))


def unkey(im):
    """Green screen to alpha, with the green spill taken out of the edges."""
    a = np.array(im.convert("RGB")).astype(np.int32)
    other = np.maximum(a[..., 0], a[..., 2])
    d = a[..., 1] - other
    alpha = np.clip((150 - d) * 255 // 100, 0, 255)
    near = nd.binary_dilation(alpha < 255, iterations=4)
    a[..., 1] = np.where(near & (d > 4), np.minimum(a[..., 1], other + 4), a[..., 1])
    return np.dstack([a, alpha]).astype(np.uint8)


def drop_specks(rgba):
    lab, n = nd.label(rgba[..., 3] > 40)
    if n > 1:
        size = nd.sum(rgba[..., 3] > 40, lab, range(1, n + 1))
        for i in np.where(size < 60)[0]:
            rgba[lab == i + 1, 3] = 0
    return rgba


def stills():
    out = {}
    for sheet, names in STILLS.items():
        a = unkey(Image.open(f"{SRC}/concept/{sheet}.png"))
        lab, n = nd.label(a[..., 3] > 40)
        size = nd.sum(a[..., 3] > 40, lab, range(1, n + 1))
        ids = sorted(np.argsort(size)[-len(names):] + 1, key=lambda i: nd.center_of_mass(lab == i)[1])
        big = np.where(np.isin(lab, ids), lab, 0)
        near = big[tuple(nd.distance_transform_edt(big == 0, return_distances=False, return_indices=True))]
        for i, name in zip(ids, names):
            b = a.copy()
            b[near != i, 3] = 0
            im = Image.fromarray(b)
            out[name] = im.crop(im.getbbox())
    return out


def frames(name, still):
    path = f"{SRC}/proto/anim-{name}.png"
    if not os.path.exists(path):
        return [still] * 8, still.height
    a = unkey(Image.open(path))
    ch, cw = a.shape[0] // 2, a.shape[1] // 4
    cells = [drop_specks(a[r * ch:(r + 1) * ch, c * cw:(c + 1) * cw].copy()) for r in range(2) for c in range(4)]
    return [Image.fromarray(c) for c in cells], None


def sprites():
    st = stills()
    for name in FIGS:
        fr, _ = frames(name, st[name])
        boxes = [f.getbbox() for f in fr]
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
        s = st[name]
        fx, fy, fr_ = FACES[name]
        r = s.height * fr_ / 2
        cx, cy = s.width * fx, s.height * fy
        face = s.crop((int(cx - r), int(cy - r), int(cx + r), int(cy + r))).resize((256, 256), Image.LANCZOS)
        back = Image.new("RGBA", (256, 256), (74, 46, 92, 255) if name in STILLS["heroes-a"] else (96, 30, 48, 255))
        back.alpha_composite(face)
        save(coin(back, name not in STILLS["heroes-a"]), "face_" + name)


def coin(pic, foe=False):
    """A round picture with a metal ring, 128 px."""
    m = Image.new("L", (512, 512))
    ImageDraw.Draw(m).ellipse([30, 30, 481, 481], fill=255)
    big = Image.new("RGBA", (512, 512))
    big.paste(pic.resize((452, 452), Image.LANCZOS), (30, 30))
    big.putalpha(Image.composite(m, Image.new("L", (512, 512)), m))
    d = ImageDraw.Draw(big)
    d.ellipse([12, 12, 499, 499], outline=(40, 22, 14, 255), width=44)
    d.ellipse([20, 20, 491, 491], outline=(226, 104, 82, 255) if foe else (236, 186, 96, 255), width=26)
    return big.resize((128, 128), Image.LANCZOS)


CARDS = ["slam", "lamp", "hold", "flare", "comeon", "doorstop",
         "brass", "oil", "beam", "dawnbreak", "clock", "fuse",
         "wrench", "windup", "bigtick", "hurry", "cluster", "boomnow",
         "smoke", "chain", "snag", "twin", "between", "sidestep",
         "cutcast", "thread", "flurry", "borrowed", "edge", "perfect"]


def grid(path):
    im = Image.open(path).convert("RGB")
    lit = nd.binary_opening(np.array(im).max(2) > 40, iterations=5)
    lab, n = nd.label(nd.binary_closing(lit, iterations=3))
    bs = [s for s in nd.find_objects(lab) if s[0].stop - s[0].start > 230 and s[1].stop - s[1].start > 330]
    bs.sort(key=lambda s: (s[0].start > im.height / 2 - 60, s[1].start))
    assert len(bs) == 6, (path, len(bs))
    return [im.crop((s[1].start + 5, s[0].start + 5, s[1].stop - 5, s[0].stop - 5)) for s in bs]


def cards():
    base = grid(f"{SRC}/concept/cards.png")
    spare = {"brakka": base[0], "zefti": base[1], "ilvane": base[2]}
    atlas = Image.new("RGB", (2048, 2048))
    for i, cid in enumerate(CARDS):
        path = f"{SRC}/proto/cards-{i // 6 + 1}.png"
        pic = grid(path)[i % 6] if os.path.exists(path) else spare["brakka" if i < 10 else "zefti" if i < 20 else "ilvane"]
        h = round(pic.width / 1.5)
        if h < pic.height:
            t = (pic.height - h) // 2
            pic = pic.crop((0, t, pic.width, t + h))
        atlas.paste(pic.resize((384, 256), Image.LANCZOS), (i % 5 * 400, i // 5 * 256))
    save(atlas, "cards")


def scenes():
    for name, src in (("stage", "concept/battle-bg"), ("stage_boss", "proto/map-stage"), ("map_day", "concept/map-day"), ("map_night", "concept/map-night")):
        path = f"{SRC}/{src}.png"
        if not os.path.exists(path): path = f"{SRC}/concept/battle-bg.png"
        save(Image.open(path).convert("RGB").resize((2048, 1024), Image.LANCZOS), name)


def metal(w, h, r, edge, fill0, fill1, tw, th, line=(236, 186, 96), dark=(38, 22, 16)):
    """A dark panel with a brass rim, drawn at 2x and stored stretched to tw x th."""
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
    P0, P1 = (52, 36, 60, 240), (24, 16, 30, 240)
    save(metal(236, 262, 14, 5, (66, 46, 74, 255), (32, 22, 38, 255), 512, 512), "card")
    save(metal(300, 196, 14, 4, P0, P1, 512, 256), "panel")
    save(metal(760, 620, 18, 5, (52, 36, 60, 250), (24, 16, 30, 250), 1024, 1024), "panel_big")
    save(metal(240, 56, 14, 4, (176, 110, 44, 255), (104, 58, 26, 255), 512, 128), "button")
    save(metal(240, 56, 14, 4, (70, 58, 74, 255), (42, 34, 48, 255), 512, 128, line=(150, 126, 96)), "button_dim")
    save(metal(40, 40, 10, 3, (70, 50, 78, 255), (36, 26, 44, 255), 128, 128), "button_small")
    save(metal(1200, 14, 7, 3, (226, 178, 100, 255), (124, 79, 32, 255), 1024, 16, line=(255, 214, 140)), "rail")
    save(metal(54, 54, 27, 4, (255, 226, 150, 255), (213, 138, 44, 255), 128, 128, line=(96, 56, 24)), "cost")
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
    # vertical fade for the top and bottom of the stage
    f = np.zeros((128, 8, 4), np.uint8)
    f[..., 3] = (np.linspace(1, 0, 128)[:, None] ** .8 * 255).astype(np.uint8)
    save(Image.fromarray(f), "fade")
    bar = np.full((16, 64, 4), 255, np.uint8)
    bar[..., :3] = (255 * (.68 + .32 * np.sin(np.linspace(.35, 2.7, 16))))[:, None, None]
    save(Image.fromarray(bar), "bar")
    # icons cut from the painted card pictures
    base = grid(f"{SRC}/concept/cards.png")
    save(coin(base[1].crop((100, 0, 400, 300)).convert("RGBA")), "face_bomb")
    b = unkeyed_bomb(base[1])
    save(b, "bomb")
    save(coin(base[0].crop((130, 20, 390, 280)).convert("RGBA")), "logo")
    base[0].crop((110, 0, 410, 300)).convert("RGBA").resize((64, 64), Image.LANCZOS).save(os.path.join(OUT, "icon.tga"))
    # threat and ward marks
    t = Image.new("RGBA", (256, 256)); d = ImageDraw.Draw(t)
    d.polygon([(128, 8), (246, 128), (128, 248), (10, 128)], fill=(60, 14, 20, 255))
    d.polygon([(128, 34), (220, 128), (128, 222), (36, 128)], fill=(255, 118, 84, 255))
    d.ellipse([92, 92, 164, 164], fill=(60, 14, 20, 255))
    save(t.resize((64, 64), Image.LANCZOS), "threat")
    t = Image.new("RGBA", (256, 256)); d = ImageDraw.Draw(t)
    pts = lambda k: [(128, 8 + k), (236 - k, 44 + k * .8), (228 - k, 150), (128, 250 - k * 1.3), (28 + k, 150), (20 + k, 44 + k * .8)]
    d.polygon(pts(0), fill=(34, 24, 40, 255)); d.polygon(pts(16), fill=(246, 214, 140, 255)); d.polygon(pts(36), fill=(76, 126, 172, 255))
    save(t.resize((64, 64), Image.LANCZOS), "ward")


def unkeyed_bomb(pic):
    """The bomb lifted off its painted background with a hand-placed outline."""
    m = Image.new("L", pic.size)
    d = ImageDraw.Draw(m)
    d.ellipse([112, 98, 326, 296], fill=255)
    d.polygon([(200, 60), (262, 60), (272, 110), (200, 110)], fill=255)
    m = m.filter(ImageFilter.GaussianBlur(2))
    im = pic.convert("RGBA"); im.putalpha(m)
    return im.crop((100, 50, 340, 300)).resize((128, 128), Image.LANCZOS)


if __name__ == "__main__":
    for step in sys.argv[1:] or ["sprites", "cards", "scenes", "chrome"]:
        globals()[step]()
