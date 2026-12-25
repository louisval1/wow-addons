# Builds every picture in Media/ from the painted sources in art-source/anime.
#   python3 tools/art.py [step ...]     sprites cards gear scenes chrome (default: all)
# Then: python3 tools/blp.py Media && find Media -name '*.tga' ! -name icon.tga -delete
# Art that hasn't been painted yet becomes a plain stand-in and is listed.
import io, multiprocessing, os, re, sys, tempfile
import numpy as np
from PIL import Image, ImageChops, ImageDraw
from scipy import ndimage as nd

HERE = os.path.dirname(os.path.abspath(__file__))
SRC, OUT = os.path.join(HERE, "../art-source/anime"), os.path.join(HERE, "../Media")
NEW = os.path.join(HERE, "../art-source/grim") # the richer fantasy look, taking over picture by picture
CELL, FOOT, TALL = 512, 490, 400
HEROES = ["krugga", "selwyn", "tazji", "orrun", "maelis"] + [h for h in ("dorrin", "fenna") if os.path.exists(f"{NEW}/atk-{h}.png")]
FIGS = HEROES[:3] + ["gnoll", "spinner", "goblin", "wight", "hexer", "golem", "ogre", "gate", "kiln", "stalker", "shaman", "treant", "hydra", "heron", "bell"] + HEROES[3:]
# the enemies' heads in the first frame, in pixels of the painted cell: centre x, centre y and size of the round portrait
HEADS = {"gnoll": (128, 208, 140), "goblin": (146, 212, 135), "spinner": (140, 372, 150), "wight": (155, 128, 125), "hexer": (122, 208, 145),
         "golem": (122, 140, 125), "ogre": (174, 172, 130), "gate": (155, 232, 200), "bell": (90, 222, 150), "kiln": (186, 134, 135), "heron": (136, 142, 130),
         "stalker": (131, 141, 130), "shaman": (134, 200, 120), "treant": (152, 210, 140), "hydra": (108, 158, 165),
         "krugga": (200, 130, 125), "orrun": (184, 115, 150), "maelis": (186, 118, 120)}

# wide frames were painted a little to the right to fit their cell: frame -> source pixels to move back
SLID = {("fig", "goblin"): {6: 9}, ("fig", "hexer"): {6: 19}, ("fig", "ogre"): {5: 10},
        ("atk", "ogre"): {5: -2}, ("atk", "gnoll"): {5: 22}, ("atk", "hexer"): {5: 13},
        ("atk", "golem"): {5: 11}, ("atk", "goblin"): {5: 3}, ("atk", "spinner"): {3: 1}, ("atk", "tazji"): {2: 1, 5: 11}}
# attack sheets are painted smaller, so that the lunges fit: how much
REACH = {"krugga": .81, "gnoll": .73, "golem": .76, "gate": 1, "ogre": .81, "goblin": .85, "spinner": .85, "wight": .85, "hexer": .85, "bell": 1, "kiln": 1, "heron": 1,
         "stalker": .79, "shaman": .90, "treant": .85, "hydra": .82, "selwyn": .77, "tazji": .85, "orrun": .79, "maelis": .81, "dorrin": .8, "fenna": .8}
CUT = tempfile.mkdtemp(prefix="px-cut-") # the trimmed frames on their way into the shared pictures
TRIES = int(os.environ.get("TRIES", 12)) # how many orders of packing are tried
PAINTED_FOOT = 470 # the line the feet stand on in a painted cell
CHARMS = ("fang", "heart", "drum", "tooth", "thorn", "feather")
LOOSE = {"selwyn", "fenna"} # heroes whose own clothes are wider than the armour
BELT = {"fenna": {2: (149, 281), 5: (190, 345), 13: (188, 345)}} # frames whose reaching arm hides where the belt is: its painted place
HEM = {"fenna": {2: 272}} # frames of which the legs were redrawn a little aside: chest pieces end above this painted line
DARK = {"gear-krugga-shadow-hb"} # sheets with a helm nearly as dark as the hair
SECOND = {"krugga": "maul", "selwyn": "orb", "tazji": "claws", "orrun": "sticks", "maelis": "recurve", "dorrin": "mattock", "fenna": "sickle"} # the weapon each hero does not start with
# where the ground lies in each scene, brought to the same height in all fights
GROUND = {"bg-canyon": 765, "bg-keep": 765, "bg-boss": 765, "bg-wilds": 765}
EDGE = 604 # where the far edge of the floor lies in the game; the feet stand on y 690, well inside it


def painted(name):
    return os.path.exists(f"{NEW}/{name}.png") or os.path.exists(f"{SRC}/{name}.png")

def source(name):
    new = f"{NEW}/{name}.png" # the repainted picture, where there is one
    path = new if os.path.exists(new) else f"{SRC}/{name}.png"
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


def cells(name):
    """The eight painted frames of a sheet, cut out of their key colour."""
    a = unkey(source(name))
    ch, cw = a.shape[0] // 2, a.shape[1] // 4
    return [drop_specks(a[r * ch:(r + 1) * ch, c * cw:(c + 1) * cw].copy()) for r in range(2) for c in range(4)]


def box(a):
    ys, xs = np.where(a[..., 3] > 30)
    return xs.min(), ys.min(), xs.max() + 1, ys.max() + 1


def place(name, kind, fr, scale=None):
    """How a sheet's cells land in the 512 cells: size and the painted x that goes in the middle, frame by frame."""
    slid = SLID.get((kind, name), {})
    boxes = [box(f) for f in fr]
    tall = PAINTED_FOOT - boxes[0][1]
    still = boxes[0] if kind == "fig" else boxes[7] # the pose that stands as the figure does at rest
    mids = [(still[0] + still[2]) / 2 + slid.get(i, 0) for i in range(8)]
    want = scale / REACH[name] if scale else TALL / tall
    k = want
    for m, bx in zip(mids, boxes):
        k = min(k, 252 / max(m - bx[0], bx[2] - m), 484 / max(1, PAINTED_FOOT - bx[1]))
    return k, want / k, mids, tall


def lay(a, k, mid, s=1):
    """One painted cell drawn into a 512 cell, feet on the line. s = the whole cell drawn smaller."""
    cell = int(np.ceil(CELL * s))
    im = Image.fromarray(a.astype(np.uint8))
    x, y = (CELL / 2 - mid * k) * s, (FOOT - PAINTED_FOOT * k) * s
    k = k * s
    # premultiplied, so no dark or coloured fringe comes in from the empty parts
    p = np.asarray(im).astype(np.float32); p[..., :3] *= p[..., 3:] / 255
    out = [np.asarray(Image.fromarray(p[..., c]).transform((cell, cell), Image.AFFINE, (1 / k, 0, -x / k, 0, 1 / k, -y / k), Image.BICUBIC)) for c in range(4)]
    al = np.clip(out[3], 0, 255)
    rgb = [np.where(al > 1, np.clip(c, 0, 255) * 255 / np.maximum(al, 1), 0) for c in out[:3]]
    return np.dstack(rgb + [al]).clip(0, 255).astype(np.uint8)


def changed(base, new, least, worn=True, dark=False):
    """What an edited sheet changed: the pixels of the new piece, cell by cell, without stray redraws.
    dark = a helm hardly darker than the hair under it: around what is surely new, a fainter change counts too."""
    out = []
    for a, b in zip(base, new):
        pa, pb = [x[..., :3].astype(np.float32) * x[..., 3:] / 255 for x in (a, b)]
        d = np.full(a.shape[:2], 999.)
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                d = np.minimum(d, nd.uniform_filter(np.abs(np.roll(pa, (dy, dx), (0, 1)) - pb).sum(-1), 3))
        sure = nd.binary_opening(d > 70)
        if dark:
            lab, _ = nd.label(nd.binary_dilation(sure, iterations=2))
            parts = [s for i, s in enumerate(nd.find_objects(lab)) if (lab[s] == i + 1).sum() > 200]
            top = min(s[0].start for s in parts)
            parts = [s for s in parts if s[0].start < top + 45]
            y0, y1, x0, x1 = top, max(s[0].stop for s in parts), min(s[1].start for s in parts), max(s[1].stop for s in parts)
            sure[y0:y1, x0:x1] |= nd.binary_closing(d > 30, iterations=2)[y0:y1, x0:x1]
        m = nd.binary_closing(sure, iterations=3)
        holes, n = nd.label(~m)
        size = nd.sum(~m, holes, range(1, n + 1))
        m |= np.isin(holes, np.where(size < 260)[0] + 1)
        lab, n = nd.label(nd.binary_dilation(m, iterations=1))
        size = nd.sum(lab > 0, lab, range(1, n + 1))
        lab[np.isin(lab, np.where(size < least)[0] + 1)] = 0
        # where the new piece is a little smaller, the old one's rim is turned into outline instead of peeping out
        rim = (lab > 0) & (a[..., 3] > 60) & (b[..., 3] < 60) & nd.binary_dilation(b[..., 3] > 120, iterations=4)
        b = b.copy()
        if worn: b[rim] = (24, 18, 34, 255)
        out.append((lab, b))
    return out


def piece(lab, b, keep=None, also=None):
    m = lab > 0 if keep is None else np.isin(lab, keep)
    if also is not None: m = m | also
    p = b.copy()
    p[..., 3] = (p[..., 3] * nd.gaussian_filter(m.astype(np.float32), .7)).clip(0, 255) # a soft cut inside the figure
    p[~nd.binary_dilation(m, iterations=1), 3] = 0
    return p


def fits(rects, W, H):
    """Places rectangles {key: (w, h)} in a W x H picture (max rects, best short side); None when they don't fit."""
    free, spots = [(0, 0, W, H)], {}
    for key, (w, h) in sorted(rects.items(), key=lambda r: (-max(r[1]), -min(r[1]))):
        w, h = w + 2, h + 2
        best = min(((min(fw - w, fh - h), max(fw - w, fh - h), x, y) for x, y, fw, fh in free if fw >= w and fh >= h), default=None)
        if not best: return None
        x, y = best[2:]
        spots[key] = (x, y)
        cut = []
        for fx, fy, fw, fh in free:
            if x >= fx + fw or x + w <= fx or y >= fy + fh or y + h <= fy: cut.append((fx, fy, fw, fh)); continue
            if x > fx: cut.append((fx, fy, x - fx, fh))
            if x + w < fx + fw: cut.append((x + w, fy, fx + fw - x - w, fh))
            if y > fy: cut.append((fx, fy, fw, y - fy))
            if y + h < fy + fh: cut.append((fx, y + h, fw, fy + fh - y - h))
        cut = list(set(cut))
        free = [r for r in cut if not any(o != r and o[0] <= r[0] and o[1] <= r[1] and o[0] + o[2] >= r[0] + r[2] and o[1] + o[3] >= r[1] + r[3] for o in cut)]
    return spots


SHAPES = sorted(((w, h) for w in (256, 512, 1024, 2048) for h in (256, 512, 1024, 2048) if max(w, h) <= 4 * min(w, h)), key=lambda s: (s[0] * s[1], abs(s[0] - s[1])))


def pack(frames, name, least=.84):
    """Trims sixteen frames, given as (picture, size, middle), and sets them aside for bundle(), which packs them together
    with others. Their size is what fits the smallest picture of their own, never larger than they were painted and never
    below `least` of that. Returns the Lua numbers, with marks where bundle() fills in the picture and the places: a and b =
    the scale of frames 0-7 and 8-15, then for each frame its place in the picture, its size and its place in the scaled cell."""
    caps = [min(1, 1 / next((f[1] for f in frames[h:h + 8] if f is not None), 1)) for h in (0, 8)]
    def cut(s):
        got = {}
        for i, f in enumerate(frames):
            if f is None: continue
            c = lay(*f, caps[i // 8] * s)
            if not (c[..., 3] > 20).any(): continue
            x0, y0, x1, y1 = box(c)
            x0, y0, x1, y1 = max(0, x0 - 2), max(0, y0 - 2), min(c.shape[1], x1 + 2), min(c.shape[0], y1 + 2)
            got[i] = (x0, y0, c[y0:y1, x0:x1])
        return got
    whole = cut(1)
    def sizes(got, s=1): return {i: (int(np.ceil(g[2].shape[1] * s)) + (s < 1), int(np.ceil(g[2].shape[0] * s)) + (s < 1)) for i, g in got.items()}
    W, H = next(sh for sh in SHAPES if fits(sizes(whole, least), *sh))
    s = next(s for s in np.arange(1, least - .001, -.01) if fits(sizes(whole, s), W, H))
    while True:
        got = cut(s) if s < 1 else whole
        spots = fits(sizes(got), W, H)
        if spots: break
        s -= .01
    lua = []
    for i, (ox, oy, pic) in sorted(got.items()):
        h, w = pic.shape[:2]
        lua.append("[%d] = {%d, %d, %d, %d, @%s:%d@}" % (i + 1, w, h, ox, oy, name, i))
    np.savez(os.path.join(CUT, name), **{str(i): g[2] for i, g in got.items()})
    print("%-32s stored at %3d%% of the painted size" % (name, round(s * 100)))
    return 'a = %.4f, b = %.4f, %s' % (caps[0] * s, caps[1] * s, ", ".join(lua))


def blocks(w, h): return (w + 5) // 4 * 4, (h + 5) // 4 * 4 # room for a picture in whole blocks of four pixels, as textures are compressed


def bundle(job):
    """Packs the trimmed frames of one group (a hero with all gear, or the monsters) into as few and as full pictures as
    it can. Frames that are the same are stored once. Returns what replaces the marks, and the size of each picture."""
    group, looks = job
    pics, same, first = {}, {}, {}
    for n in looks:
        for i, p in np.load(os.path.join(CUT, n + ".npz")).items():
            key = (p.shape, p.tobytes())
            same[n, i] = first.setdefault(key, (n, i))
            if same[n, i] == (n, i): pics[n, i] = p
    room = {k: blocks(p.shape[1], p.shape[0]) for k, p in pics.items()}
    def area(keys): return sum(room[k][0] * room[k][1] for k in keys)
    def tight(keys, W, H): return fits({k: (room[k][0] - 2, room[k][1] - 2) for k in keys}, W, H) if area(keys) <= W * H else None
    rng, best = np.random.default_rng(1), None
    for turn in range(TRIES):
        order = sorted(looks, key=lambda n: -area([k for k in pics if k[0] == n]) * (rng.uniform(.3, 3) if turn else 1))
        left, sheets = [k for n in order for k in sorted(pics, key=lambda k: -max(room[k])) if k[0] == n], []
        while left:
            whole = next((s for s in SHAPES if tight(left, *s)), None)
            if whole: # the rest, in one picture or in two smaller ones, whichever takes less room
                pairs = sorted((a[0] * a[1] + b[0] * b[1], a, b) for a in SHAPES for b in SHAPES if a[0] * a[1] >= b[0] * b[1])
                for total, a, b in pairs:
                    if total >= whole[0] * whole[1] or total * .96 < area(left): continue
                    inside = []
                    for k in left:
                        if tight(inside + [k], *a): inside.append(k)
                    rest = [k for k in left if k not in set(inside)]
                    if tight(rest, *b) is not None: sheets += [(a, inside), (b, rest)]; break
                else: sheets.append((whole, left))
                break
            lo, hi = 0, len(left) # the most frames in order that fit, then any small ones of the next looks in the gaps
            while hi - lo > 1:
                mid = (lo + hi) // 2
                if tight(left[:mid], *SHAPES[-1]): lo = mid
                else: hi = mid
            inside = left[:lo]
            near = {n for n in order if n in {k[0] for k in left[lo:lo + (24 if group == "foes" else 999)]}}
            misses = 0
            for k in sorted((k for k in left[lo:] if k[0] in near), key=lambda k: -max(room[k])):
                if misses > 30 or area(inside) > .97 * SHAPES[-1][0] * SHAPES[-1][1]: break
                if tight(inside + [k], *SHAPES[-1]): inside.append(k)
                else: misses += 1
            sheets.append((SHAPES[-1], inside))
            left = [k for k in left if k not in set(inside)]
        total = sum(w * h for (w, h), _ in sheets)
        if best is None or total < best[0]: best = (total, sheets)
    places, sizes = {}, {}
    for s, ((W, H), inside) in enumerate(best[1]):
        name, sheet = "%s_%d" % (group, s + 1), np.zeros((H, W, 4), np.uint8)
        for k, (x, y) in tight(inside, W, H).items():
            sheet[y:y + pics[k].shape[0], x:x + pics[k].shape[1]] = pics[k]
            places[k] = '%d, %d, "%s"' % (x, y, name)
        sizes[name] = (W, H)
        save(Image.fromarray(sheet), name)
        print("%-10s %4d x %-4d %3d%% full, %d frames" % (name, W, H, 100 * area(inside) / W / H, len(inside)))
    return {"%s:%s" % k: places[v] for k, v in same.items()}, sizes


def film(fa, fb, a, b): return [(f, k, mids[i]) for fr, (k, mids) in ((fa, a), (fb, b)) for i, f in enumerate(fr)]


def sprites():
    with multiprocessing.Pool(4) as pool: done = dict(zip(FIGS, pool.map(figure, FIGS)))
    names = [f[:-4] for f in sorted(os.listdir(CUT))]
    owner = lambda n: next((h for h in HEROES if n.split("_")[1] == h), "foes")
    groups = [(g, [n for n in names if owner(n) == g]) for g in HEROES + ["foes"]]
    marks, sizes = {}, {}
    with multiprocessing.Pool(4) as pool:
        for m, s in pool.imap_unordered(bundle, groups[::-1]): marks.update(m); sizes.update(s)
    fill, big, worn = ({n: done[n][k] for n in FIGS if done[n][k] is not None} for k in range(3))
    write(fill, big, worn, {look: v for n in FIGS for look, v in done[n][3].items()}, marks, sizes)


def figure(name):
    fa, fb = cells("anim-" + name), cells("atk-" + name)
    ka, _, ma, tall = place(name, "fig", fa)
    kb, big, mb, _ = place(name, "atk", fb, ka)
    frames = film(fa, fb, (ka, ma), (kb, mb))
    if name not in HEROES: frames[4:8] = [None] * 4 # the enemies' old attack, which the attack sheet replaces
    looks = {name: pack(frames, "fig_" + name)}
    portrait(name, fa[0])
    return tall * ka, big, wear(name, fa, fb, (ka, ma), (kb, mb), cells("trinkets"), looks) if name in HEROES else None, looks


def write(fill, big, worn, looks, marks, sizes):
    text = io.StringIO()
    with text as f:
        f.write("-- Written by tools/art.py: how the painted figures and the gear cut for them fit together.\nlocal ADDON, ns = ...\n")
        f.write("-- how tall each first frame is in its 512 cell, and how much larger the attack sheet is drawn\n")
        f.write("ns.FILL = {%s}\n" % ", ".join("%s = %d" % (n, round(v)) for n, v in fill.items()))
        f.write("ns.BIG = {%s}\n" % ", ".join("%s = %.4f" % (n, v) for n, v in big.items()))
        f.write("-- the pictures that hold the frames, with their size: those of one hero, or those of the monsters, share a few\n")
        f.write("ns.SHEETS = {%s}\n" % ", ".join("%s = {%d, %d}" % (n, *s) for n, s in sorted({**sizes, **{"charm_" + c: (128, 128) for c in CHARMS}}.items())))
        f.write("-- every figure, frame by frame: size, place in its cell, place in its picture, picture; a and b = the scale of frames 1-8 and 9-16\nns.LOOKS = {\n")
        f.write("".join("    %s = {%s},\n" % x for x in looks.items()) + "}\n")
        f.write("-- each piece of gear in the same way\nns.WORN = {\n")
        for n in HEROES:
            f.write("    %s = {\n" % n + "".join("        %s = %s,\n" % (k, v if v == "true" else "{%s}" % v) for k, v in worn[n].items()) + "    },\n")
        f.write("}\n")
        lua = re.sub("@([^@]+)@", lambda m: marks[m[1]], f.getvalue())
    open(os.path.join(HERE, "../Art.lua"), "w").write(lua)


def wear(name, fa, fb, a, b, charms, looks):
    """Cuts every piece of gear out of the sheets that show the hero wearing it."""
    out, chests = {}, []
    kinds = ("fire", "frost", "nature", "shadow")
    # wide sleeves would show around a narrow chest piece: cut away whatever any of them leaves uncovered
    loose, hand = {}, {}
    if name in LOOSE:
        for part, base in (("a", fa), ("b", fb)):
            second = cells(f"wpn-{name}-{part}")
            hand[part] = [lab > 0 for lab, _ in changed(base, second, 250, False)] # where the weapon is held
            for tail, own in (("c", base), ("co", second)):
                if not painted(f"gear-{name}-fire-{tail}-{part}"): continue
                new = [cells(f"gear-{name}-{kind}-{tail}-{part}") for kind in kinds]
                loose[tail + part] = []
                for i, a_ in enumerate(own):
                    u = np.any([(a_[..., 3] > 25) & (n[i][..., 3] < 60) for n in new], 0)
                    loose[tail + part].append(nd.binary_dilation(nd.binary_opening(u, iterations=2), iterations=5))
    def both(sheet, least, split=None):
        res = []
        tail = sheet.rsplit("-", 1)[1]
        for base, (k, mids), part in ((fa, a, "a"), (fb, b, "b")):
            if not painted(f"{sheet}-{part}"): return None
            if tail == "co": base = cells(f"wpn-{name}-{part}")
            for i, (lab, pic) in enumerate(changed(base, cells(f"{sheet}-{part}"), least, not sheet.startswith("wpn"), sheet in DARK)):
                if tail == "hb" and hand: lab[hand[part][i]] = 0
                if tail == "c" and hand: # specks of the redrawn weapon are not armour
                    for n in np.unique(lab[lab > 0]):
                        if (lab == n).sum() < 900 and hand[part][i][lab == n].mean() > .6: lab[lab == n] = 0
                    if part == "a" and i in HEM.get(name, {}): lab[HEM[name][i]:] = 0
                keep = split(lab, box(base[i])) if split else None
                also = loose[tail + part][i] if tail + part in loose else None
                res.append((piece(lab, pic, keep, also), k, mids[i]))
        return res
    def low(lab, bx): # boots lie in the bottom of the figure
        return [i + 1 for i, s in enumerate(nd.find_objects(lab)) if s and s[0].stop > bx[3] - (bx[3] - bx[1]) * .22]
    def high(lab, bx):
        got = [((lab[s] == i + 1).sum(), i + 1) for i, s in enumerate(nd.find_objects(lab)) if s and s[0].stop <= bx[3] - (bx[3] - bx[1]) * .22]
        return [i for n, i in got if n > 900 and n > max(got)[0] * .25]
    for kind in kinds:
        for item, sheet, split in (("helm_" + kind, "hb", high), ("boots_" + ("iron" if kind == "fire" else kind), "hb", low), ("chest_" + kind, "c", None)):
            cuts = both(f"gear-{name}-{kind}-{sheet}", 250, split)
            if not cuts: continue
            if split is None: chests.append([lay(*c) for c in cuts])
            out[item] = pack(cuts, f"worn_{name}_{item}")
            cuts = both(f"gear-{name}-{kind}-co", 250) if sheet == "c" else None
            if cuts: out[item + "_" + SECOND[name]] = pack(cuts, f"worn_{name}_{item}_{SECOND[name]}")
    cuts = both("wpn-" + name, 250)
    if cuts:
        item = SECOND[name]
        out["weapon"] = 'id = "%s", ' % item + pack(cuts, f"worn_{name}_{item}")
        sheets = [cells(f"wpn-{name}-{part}") for part in "ab"]
        looks[name + "_" + item] = pack(film(*sheets, a, b), f"fig_{name}_{item}")
        if loose:
            for who, frs, tail in ((name, (fa, fb), "c"), (name + "_" + item, sheets, "co")):
                if tail + "a" not in loose: # no chest pieces painted for the second weapon: those of the first, but never its own hand and handle
                    for part in "ab": loose[tail + part] = [u & ~h for u, h in zip(loose["c" + part], hand[part])]
                if tail + "a" in loose:
                    looks[who + "_bare"] = pack(film(*([bare(c, u) for c, u in zip(fr, loose[tail + part])] for fr, part in zip(frs, "ab")), a, b), f"fig_{who}_bare")
    if loose: out["bare"] = "true"
    if chests: # a charm hangs from the belt, where the chest piece ends
        belt = []
        for i in range(16):
            m = np.mean([c[i][..., 3] > 60 for c in chests], 0) > .5
            ys, xs = np.where(m)
            near = np.abs(xs - np.median(xs)) < 48 # the torso, not a reaching arm
            xs, ys = xs[near], ys[near]
            low_ = np.percentile(ys, 96); row = xs[ys > low_ - 26]
            belt.append((int(np.median(row)), int(low_)))
        for i, (x, y) in BELT.get(name, {}).items():
            k, mids = a if i < 8 else b
            belt[i] = round(CELL / 2 + (x - mids[i % 8]) * k), round(FOOT + (y - PAINTED_FOOT) * k)
        for n, item in enumerate(CHARMS):
            x0, y0, x1, y1 = box(charms[n])
            pic = Image.fromarray(charms[n][y0:y1, x0:x1]); size = 66
            pic = pic.resize((round(pic.width * size / pic.height), size), Image.LANCZOS)
            sheet = Image.new("RGBA", (128, 128)); sheet.paste(pic, (0, 0)); save(sheet, "charm_" + item)
            out[item] = 'a = 1, b = 1, ' + ", ".join('[%d] = {%d, %d, %d, %d, 0, 0, "charm_%s"}' % (i + 1, pic.width, size, bx - pic.width // 2, by - 8, item) for i, (bx, by) in enumerate(belt))
    return out


def bare(a, u):
    a = a.copy(); a[u, 3] = 0
    return a


def portrait(name, a):
    x0, y0, x1, y1 = box(a)
    s = Image.fromarray(a)
    cx, cy, r = HEADS.get(name) or ((x0 + x1) / 2, y0 + (y1 - y0) * .15, (y1 - y0) * .36)
    r = r / 2
    face = s.crop((int(cx - r), int(cy - r), int(cx + r), int(cy + r))).resize((256, 256), Image.LANCZOS)
    back = Image.new("RGBA", (256, 256), (92, 176, 236, 255) if name in HEROES else (128, 40, 74, 255))
    back.alpha_composite(face)
    save(coin(back, name not in HEROES), "face_" + name)


def effects():
    for name in ("slash", "impact", "fire", "frost", "nature", "shadow", "guard", "power", "whirl", "claw", "stun", "drain"):
        im = source("fx-" + name).convert("RGB")
        out = Image.new("RGB", (1024, 512))
        for i in range(8):
            c = im.crop((i % 4 * 384, i // 4 * 512 + 64, i % 4 * 384 + 384, i // 4 * 512 + 448))
            out.paste(c.resize((256, 256), Image.LANCZOS), (i % 4 * 256, i // 4 * 256))
        a = np.asarray(out); a = np.maximum(a.astype(np.int16) - 6, 0).astype(np.uint8) # true black stays unseen
        save(Image.fromarray(np.dstack([a, np.full(a.shape[:2], 255, np.uint8)])), "fx_" + name)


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


def vivid(im):
    """Small card pictures need a little more light and colour than the big paintings to read well."""
    from PIL import ImageEnhance
    im = ImageEnhance.Brightness(im).enhance(1.07)
    return ImageEnhance.Color(ImageEnhance.Contrast(im).enhance(1.1)).enhance(1.2)


def cards():
    # the order of W.CARD_ORDER in Widgets.lua
    atlas = Image.new("RGB", (2048, 2048))
    i = 0
    for sheet in ("w1", "w2", "m1", "m2", "r1", "r2"):
        im = source("cards-" + sheet)
        for pic in panels(im, 3, 2) if im else blank(6, 384, 256):
            atlas.paste(fit(pic, 384, 256), (i % 5 * 400, i // 5 * 256))
            i += 1
    save(vivid(atlas), "cards")
    # the second dozen of each hero, in the order of W.MORE_ORDER, and the special moves
    more = Image.new("RGB", (2048, 2048))
    i = 0
    for sheet in ("w3", "w4", "m3", "m4", "r3", "r4"):
        im = source("cards-" + sheet)
        for pic in panels(im, 3, 2) if im else blank(6, 384, 256):
            more.paste(fit(pic, 384, 256), (i % 5 * 400, i // 5 * 256))
            i += 1
    save(vivid(more), "cards2")
    for hero, letter in (("orrun", "s"), ("maelis", "h"), ("dorrin", "p"), ("fenna", "d")): # later heroes: all 24 pictures on a sheet of their own
        if not painted(f"cards-{letter}1"): continue
        own = Image.new("RGB", (2048, 2048))
        i = 0
        for n in "1234":
            im = source(f"cards-{letter}{n}")
            for pic in panels(im, 3, 2) if im else blank(6, 384, 256):
                own.paste(fit(pic, 384, 256), (i % 5 * 400, i // 5 * 256))
                i += 1
        save(vivid(own), "cards_" + hero)
    if painted("actions-2"):
        moves = Image.new("RGB", (2048, 1024))
        for i, pic in enumerate(panels(source("actions-2"), 3, 2) + (panels(source("actions-3"), 3, 2)[:2] if painted("actions-3") else [])):
            moves.paste(fit(pic, 384, 256), (i % 5 * 400, i // 5 * 256))
        save(vivid(moves), "actions2")
    moves = Image.new("RGB", (2048, 1024))
    im = source("actions")
    for i, pic in enumerate(panels(im, 3, 2) if im else blank(6, 384, 256)):
        moves.paste(fit(pic, 384, 256), (i % 5 * 400, i // 5 * 256))
    save(vivid(moves), "actions")


def gear():
    # the order of D.ITEM_ORDER in Data.lua, 8 to a row
    atlas = Image.new("RGB", (1024, 512))
    i = 0
    for sheet in ("gear-1", "gear-2", "gear-3"):
        im = source(sheet)
        for pic in (panels(im, 4, 3) if im else blank(12, 128, 128))[:32 - i]: # the atlas holds 32
            atlas.paste(fit(pic, 128, 128), (i % 8 * 128, i // 8 * 128))
            i += 1
    save(atlas, "gear")
    # round symbols: schools, guard, power, waiting, health, gold, forge, train
    im = source("icons-1")
    out = Image.new("RGBA", (512, 512))
    for i, pic in enumerate(panels(im, 4, 3) if im else blank(12, 128, 128)):
        pic = fit(pic, 256, 256).convert("RGB")
        room = Image.new("RGB", (256, 256), pic.getpixel((8, 8))) # so the rim doesn't cut the corners of the picture
        room.paste(pic.resize((232, 232), Image.LANCZOS), (12, 12))
        out.paste(coin(room.convert("RGBA")), (i % 4 * 128, i // 4 * 128))
    im = source("icons-2") # armor, oil, book, torn page
    if im:
        for i, pic in enumerate(panels(im, 2, 2)):
            pic = fit(pic, 232, 232).convert("RGB")
            room = Image.new("RGB", (256, 256), pic.getpixel((8, 8))); room.paste(pic, (12, 12))
            out.paste(coin(room.convert("RGBA")), (i * 128, 384))
    save(out, "icons")


def signs():
    """The symbols on the small buttons at the top right, drawn here: 4 to a row, in the order of W.SIGNS."""
    S, big = 8, 128 * 8
    def dot(d, x, y, r): d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=255)
    def line(d, pts, r=6.5): # a thick line with round ends
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            n = max(2, int(max(abs(x1 - x0), abs(y1 - y0)) * 3))
            for i in range(n + 1): dot(d, x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n, r)
    def arc(d, x, y, r, a, b, w=6.5): line(d, [(x + r * np.cos(np.radians(t)), y + r * np.sin(np.radians(t))) for t in range(a, b + 1, 3)], w)
    def speed(n):
        def draw(d):
            for i in range(n):
                x = 64 + (i - (n - 1) / 2) * 32
                line(d, [(x - 12, 36), (x + 13, 64), (x - 12, 92)], 7.5)
        return draw
    def speaker(d):
        d.polygon([(x * S, y * S) for x, y in ((18, 48), (36, 48), (60, 26), (60, 102), (36, 80), (18, 80))], fill=255)
    def sound(d): speaker(d); arc(d, 62, 64, 20, -45, 45, 5.5); arc(d, 62, 64, 40, -45, 45, 5.5)
    def mute(d): speaker(d); line(d, [(76, 48), (108, 80)]); line(d, [(108, 48), (76, 80)])
    def wind(d):
        line(d, [(18, 50), (70, 50)]); arc(d, 70, 36, 14, -150, 90)
        line(d, [(18, 70), (92, 70)]); arc(d, 92, 56, 14, -120, 90)
        line(d, [(30, 90), (62, 90)]); arc(d, 62, 101, 11, -90, 130)
    def question(d): arc(d, 64, 46, 21, -170, 60, 8); line(d, [(74.5, 64), (64, 76), (64, 82)], 8); dot(d, 64, 104, 9.5)
    def bars(d):
        for y in (36, 64, 92): line(d, [(30, y), (98, y)], 7.5)
    def cross(d): line(d, [(34, 34), (94, 94)], 9); line(d, [(94, 34), (34, 94)], 9)
    out = Image.new("RGBA", (512, 512))
    for i, (draw, barred) in enumerate(((speed(1), 0), (speed(2), 0), (speed(3), 0), (sound, 0), (mute, 0), (wind, 0), (wind, 1), (question, 0), (cross, 0), (bars, 0))):
        m = Image.new("L", (big, big)); draw(ImageDraw.Draw(m))
        if barred: # struck out, with a gap beside the bar
            d = ImageDraw.Draw(m)
            d.line([24 * S, 108 * S, 108 * S, 20 * S], fill=0, width=30 * S)
            line(d, [(26, 106), (106, 22)], 7)
        ink = np.array(m.resize((128, 128), Image.LANCZOS)).astype(np.float32) / 255
        rim = np.clip(nd.gaussian_filter(nd.grey_dilation(ink, footprint=np.hypot(*np.mgrid[-5:6, -5:6]) <= 5), .8), 0, 1)
        shade = np.linspace(1.04, .8, 128)[:, None, None] * np.array([250, 232, 196])
        rgb = shade * ink[..., None] + np.array([22, 15, 10]) * (1 - ink[..., None])
        out.paste(Image.fromarray(np.dstack([np.clip(rgb, 0, 255), rim * 255]).astype(np.uint8)), (i % 4 * 128, i // 4 * 128))
    save(out, "signs")


def shaft():
    """The arrow Maelis shoots, pointing right in the middle of a square, so that it can be turned."""
    S = 4
    im = Image.new("RGBA", (256 * S, 256 * S)); d = ImageDraw.Draw(im)
    def poly(pts, c): d.polygon([(x * S, y * S) for x, y in pts], fill=c)
    dark = (34, 22, 14, 255)
    poly([(20, 124), (210, 124), (210, 119), (250, 128), (210, 137), (210, 132), (20, 132)], dark)
    for s in (1, -1):
        def m(pts): return [(x, 128 + s * y) for x, y in pts]
        poly(m([(4, 21), (44, 21), (72, 0), (24, 0)]), dark)
        poly(m([(12, 17), (42, 17), (62, 2), (26, 2)]), (238, 230, 212, 255) if s < 0 else (196, 184, 160, 255))
        poly(m([(20, 11), (47, 11), (50, 9), (21.5, 9)]), (150, 44, 40, 255))
    poly([(24, 126), (212, 126), (212, 130), (24, 130)], (196, 140, 84, 255))
    poly([(24, 126), (212, 126), (212, 127.6), (24, 127.6)], (236, 190, 128, 255))
    poly([(213, 122), (244, 128), (213, 128)], (240, 244, 250, 255))
    poly([(213, 128), (244, 128), (213, 134)], (150, 164, 184, 255))
    save(im.resize((256, 256), Image.LANCZOS), "shaft")


def scenes():
    for name, src in (("bg_canyon", "bg-canyon"), ("bg_keep", "bg-keep"), ("bg_boss", "bg-boss"), ("bg_wilds", "bg-wilds"), ("bg_camp", "bg-camp"), ("key", "key-bell")):
        cut = source(src.replace("bg-", "front-")) if name.startswith("bg_") else None # the land alone, over a moving sky
        im = cut or source(src) or Image.new("RGB", (1536, 1024), (44, 50, 60))
        im = Image.fromarray(unkey(im)) if cut else im.convert("RGB")
        g = GROUND.get(src, 750)
        if name != "key" and name != "bg_camp": # what is below the ground line is stretched to fit
            low = im.crop((0, g, im.width, im.height)).resize((im.width, im.height - EDGE), Image.LANCZOS)
            top = im.crop((0, max(0, g - EDGE), im.width, g))
            im = Image.new(im.mode, im.size)
            im.paste(top, (0, EDGE - top.height)); im.paste(low, (0, EDGE))
        save(im.resize((2048, 1024), Image.LANCZOS), name)
    for name in ("canyon", "keep", "boss", "wilds"):
        im = source("sky-" + name)
        if im: save(im.convert("RGB").resize((2048, 1024), Image.LANCZOS), "sky_" + name)
    for src, name, slope in (("canyon", "canyon", 0), ("keep", "keep", .376), ("keep", "keep2", .13)): # the bars in the keep slope
        im = source("flags-" + src)
        if not im: continue
        im, out = Image.fromarray(unkey(im)), Image.new("RGBA", (1536, 1024))
        for i in range(6):
            x, y = i % 3 * 512, i // 3 * 512
            c = im.crop((x, y, x + 512, y + 512)).transform((512, 512), Image.AFFINE, (1, 0, 0, -slope, 1, slope * 256), Image.BICUBIC)
            out.paste(c, (x, y))
        save(out.resize((1024, 1024), Image.LANCZOS), "flags_" + name)
    im = source("drift")
    if im:
        a = unkey(im); h, w = a.shape[0] // 2, a.shape[1] // 4
        for i, name in enumerate(("leaf", "leaf_dry", None, "firefly", "ember", "bird", "bird_down", None)):
            if not name: continue
            c = Image.fromarray(drop_specks(a[i // 4 * h:(i // 4 + 1) * h, i % 4 * w:(i % 4 + 1) * w].copy()))
            c.thumbnail((120, 120), Image.LANCZOS)
            out = Image.new("RGBA", (128, 128)); out.paste(c, (64 - c.width // 2, 64 - c.height // 2)); save(out, name)


def worldmap():
    for part in ("left", "right"): # two sheets that join into one land
        im = source("map-" + part) or source("map-world") or Image.new("RGB", (1536, 1024), (150, 110, 80))
        save(im.convert("RGB").resize((2048, 1024), Image.LANCZOS), "map_" + part)
    out = Image.new("RGBA", (1024, 512))
    im = source("map-icons")
    a = unkey(im) if im else None
    for i in range(8):
        if im:
            h, w = a.shape[0] // 2, a.shape[1] // 4
            c = drop_specks(a[i // 4 * h:(i // 4 + 1) * h, i % 4 * w:(i % 4 + 1) * w].copy())
            x0, y0, x1, y1 = box(c)
            pic = Image.fromarray(c[y0:y1, x0:x1])
            k = 236 / max(pic.size)
            pic = pic.resize((round(pic.width * k), round(pic.height * k)), Image.LANCZOS)
        else:
            pic = Image.new("RGBA", (200, 200), (60 + 25 * i, 90, 220 - 25 * i, 255))
        out.paste(pic, (i % 4 * 256 + 128 - pic.width // 2, i // 4 * 256 + 128 - pic.height // 2))
    save(out, "mapicons")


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


def nine(im, c, w, h, k):
    """Stretches a painted frame to w x h: the corners (c wide in the painting, k wide here) keep their shape."""
    sw, sh = im.size
    out = Image.new("RGBA", (w, h))
    xs, ys = ((0, c, k, 0), (c, sw - c, w - 2 * k, k), (sw - c, sw, k, w - k)), ((0, c, k, 0), (c, sh - c, h - 2 * k, k), (sh - c, sh, k, h - k))
    for x0, x1, dw, dx in xs:
        for y0, y1, dh, dy in ys:
            out.paste(im.crop((x0, y0, x1, y1)).resize((dw, dh), Image.LANCZOS), (dx, dy))
    return out


def painted_chrome():
    """Panels, buttons and the card frame from the painted sheets, where they exist."""
    if not os.path.exists(f"{NEW}/ui-panel.png"): return False
    def cut(name, x, y, w, h):
        return Image.fromarray(unkey(source(name))).crop((x, y, x + w, y + h))
    def box(im, c, w, h, rim, tw, th): # rim: how wide the painted frame is drawn, in game pixels
        k = max(2, round(c * rim[1] * 2 / rim[0]))
        return nine(im, c, w * 2, h * 2, k).resize((tw, th), Image.LANCZOS)
    panel, buttons = cut("ui-panel", 744, 167, 744, 698), Image.fromarray(unkey(source("ui-buttons")))
    part = lambda x, y, w, h: buttons.crop((x, y, x + w, y + h))
    save(box(cut("ui-card", 410, 26, 716, 972), 80, 206, 286, (48, 11), 512, 512), "card")
    save(nine(panel.crop((3, 3, 741, 695)), 90, 512, 512, 90), "panel9") # put together from nine pieces in W.Panel, so the corners never stretch
    save(box(part(41, 433, 1452, 141), 60, 900, 88, (141, 88), 1024, 128), "strip")
    save(box(part(58, 139, 673, 177), 80, 240, 56, (177, 56), 512, 128), "button")
    save(box(part(802, 139, 676, 177), 80, 240, 56, (177, 56), 512, 128), "button_dim")
    save(part(342, 682, 281, 278).resize((128, 128), Image.LANCZOS), "button_small")
    save(part(886, 654, 328, 330).resize((128, 128), Image.LANCZOS), "cost")
    return True


def chrome():
    P0, P1 = (38, 58, 112, 252), (18, 26, 62, 252)
    if not painted_chrome():
      save(metal(206, 286, 12, 5, (44, 66, 128, 255), (20, 28, 66, 255), 512, 512), "card")
      save(metal(256, 256, 14, 4, P0, P1, 512, 512), "panel9")
      save(metal(900, 88, 14, 4, P0, P1, 1024, 128), "strip")
      save(metal(240, 56, 14, 4, (255, 104, 72, 255), (206, 38, 62, 255), 512, 128), "button")
      save(metal(240, 56, 14, 4, (96, 108, 140, 255), (64, 74, 106, 255), 512, 128, line=(170, 180, 204)), "button_dim")
      save(metal(40, 40, 10, 3, (66, 98, 178, 255), (34, 50, 106, 255), 128, 128), "button_small")
      save(metal(54, 54, 27, 4, (255, 190, 52, 255), (244, 104, 30, 255), 128, 128, line=(255, 250, 232)), "cost")
    # glows are white, tinted in game
    save(soft(256, 256, lambda r, x, y: np.clip(1 - r, 0, 1) ** 1.8), "glow")
    save(soft(512, 256, lambda r, x, y: np.clip(1 - r, 0, 1) ** 1.3 * (.75 + .25 * np.sin(x / 31 + np.sin(y / 23) * 2))), "fog")
    dash = Image.new("RGBA", (256, 128), (34, 22, 30, 0)) # one step of a path on the map
    d = ImageDraw.Draw(dash)
    d.rounded_rectangle([14, 14, 241, 113], 48, fill=(34, 22, 30, 235)); d.rounded_rectangle([42, 38, 213, 89], 26, fill=(255, 255, 255, 255))
    save(dash.resize((64, 32), Image.LANCZOS), "dash")
    save(soft(256, 64, lambda r, x, y: np.clip(1.2 * (1 - r), 0, 1) ** 1.2), "shadow")
    save(soft(256, 256, lambda r, x, y: np.exp(-((r - .8) / .07) ** 2) + .25 * np.exp(-((r - .7) / .16) ** 2)), "ring")

    # the ring under the monster aimed at, seen from the side, and the arrow above it: red and gold inside a dark edge
    y, x = np.mgrid[0:512, 0:512]
    rr = np.hypot((x - 255.5) / 256, (y - 255.5) / 256)
    tick = np.abs(np.sin(np.arctan2(y - 255.5, x - 255.5) * 2)) > .985
    aim = np.zeros((512, 512, 4), np.uint8)
    for lo, hi, c in ((.66, .99, (24, 8, 6)), (.70, .95, (232, 52, 28)), (.75, .81, (255, 206, 84))):
        m = (rr > lo) & (rr < hi); aim[m] = c + (255,)
    aim[tick & (rr > .56) & (rr < .75)] = (255, 206, 84, 255)
    save(Image.fromarray(aim).resize((256, 64), Image.LANCZOS), "aim")
    arrow = Image.new("RGBA", (512, 512)); d = ImageDraw.Draw(arrow)
    for grow, c in ((34, (24, 8, 6)), (0, (255, 206, 84)), (-34, (232, 52, 28))):
        d.polygon([(256, 440 + grow * 1.3), (70 - grow * 1.5, 130 - grow), (256, 200 - grow), (442 + grow * 1.5, 130 - grow)], fill=c + (255,))
    save(arrow.resize((128, 128), Image.LANCZOS), "arrow")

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


def lit(im):
    """A picture painted on black: how bright a spot is becomes how solid it is."""
    a = np.array(im.convert("RGB")).astype(np.float32)
    top = a.max(2)
    alpha = np.clip((top - 10) * 1.9, 0, 255)
    rgb = np.clip(a * 255 / np.maximum(top, 1)[..., None], 0, 255) # full strength colour under the alpha
    return Image.fromarray(np.dstack([rgb, alpha]).astype(np.uint8))


def ambience():
    """Fire, lightning, dust and smoke for the scenes and the fights."""
    im = source("fx-flame")
    if im: save(lit(im).resize((1024, 512), Image.LANCZOS), "flame")
    im = source("fx-bolt")
    if im: save(lit(im).resize((1024, 1024), Image.LANCZOS), "bolt")
    im = source("fx-puff")
    if im: save(Image.fromarray(unkey(im)).resize((1024, 512), Image.LANCZOS), "puff")
    im = source("campfire")
    if im:
        pic = Image.fromarray(unkey(im))
        pic = pic.crop(pic.getbbox())
        side = max(pic.size)
        sq = Image.new("RGBA", (side, side))
        sq.paste(pic, ((side - pic.width) // 2, side - pic.height))
        save(sq.resize((512, 512), Image.LANCZOS), "campfire")


if __name__ == "__main__":
    for step in sys.argv[1:] or ["sprites", "effects", "cards", "gear", "signs", "shaft", "scenes", "worldmap", "chrome", "ambience"]:
        globals()[step]()
