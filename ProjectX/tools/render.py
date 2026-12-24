# Draws a layout dumped by tests/wowmock.lua (mock.dump) into a picture, so the
# real addon code can be looked at without the game client.
#   python3 tools/render.py layout.txt OUT.jpg [SCALE]
# Text uses a stand-in font, so widths are close to, not exactly, the game's.
import math, os, re, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
MEDIA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../Media")
FONT = "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"
W, H = 1536, 1024
cache = {}


def tex(name):
    if name not in cache:
        for ext in (".blp", ".tga"):
            p = os.path.join(MEDIA, name + ext)
            if os.path.exists(p): cache[name] = Image.open(p).convert("RGBA"); break
        else: raise SystemExit("missing texture " + name)
    return cache[name]


def put(canvas, part, px, py, add, clip):
    x0, y0 = max(px, clip[0], 0), max(py, clip[1], 0)
    x1, y1 = min(px + part.width, clip[2], canvas.width), min(py + part.height, clip[3], canvas.height)
    if x1 <= x0 or y1 <= y0: return
    part = part.crop((x0 - px, y0 - py, x1 - px, y1 - py))
    if not add: canvas.alpha_composite(part, (x0, y0)); return
    a = np.asarray(part).astype(np.uint16)
    b = np.asarray(canvas.crop((x0, y0, x1, y1))).astype(np.uint16)
    b = b.copy(); b[..., :3] = np.minimum(255, b[..., :3] + a[..., :3] * a[..., 3:] // 255)
    canvas.paste(Image.fromarray(b.astype(np.uint8)), (x0, y0))


def main():
    S = float(sys.argv[3]) if len(sys.argv) > 3 else 1
    canvas = Image.new("RGBA", (int(W * S), int(H * S)), (24, 26, 30, 255))
    fonts = {}
    for line in open(sys.argv[1], encoding="utf-8"):
        f = line.rstrip("\n").split("\t")
        x, y, w, h = (float(v) * S for v in f[2:6])
        if f[0] == "T":
            l, r, t, b, cr, cg, cb, ca, rot = (float(v) for v in f[6:15])
            clip = [int(max(-1e5, min(1e5, float(v) * S))) for v in f[15:19]]
            add = f[19] == "ADD"
            if w < .5 or h < .5 or ca <= .01: continue
            iw, ih = max(1, round(w)), max(1, round(h))
            if f[1] == "SOLID": part = Image.new("RGBA", (iw, ih), (255, 255, 255, 255))
            else:
                src = tex(f[1]); sw, sh = src.size
                fl, ft = l > r, t > b
                l, r, t, b = min(l, r), max(l, r), min(t, b), max(t, b)
                if r > 1.0001: # a picture that repeats sideways
                    twice = Image.new("RGBA", (sw * 2, sh)); twice.paste(src, (0, 0)); twice.paste(src, (sw, 0)); src = twice
                part = src.resize((iw, ih), Image.BILINEAR, (l * sw, t * sh, r * sw, b * sh), reducing_gap=2)
                if fl: part = part.transpose(Image.FLIP_LEFT_RIGHT)
                if ft: part = part.transpose(Image.FLIP_TOP_BOTTOM)
            if (cr, cg, cb, ca) != (1, 1, 1, 1):
                part = Image.merge("RGBA", [c.point(lambda v, m=m: v * m) for c, m in zip(part.split(), (cr, cg, cb, ca))])
            px, py = round(x), round(y)
            if abs(rot) > 1e-3:
                part = part.rotate(math.degrees(rot), Image.BICUBIC, expand=True)
                px -= (part.width - iw) // 2; py -= (part.height - ih) // 2
            put(canvas, part, px, py, add, clip)
        else:
            size = round(float(f[6]) * S)
            cr, cg, cb, ca = (float(v) for v in f[7:11])
            jh, jv, wrap, outline = f[11], f[12], f[13] == "wrap", f[14] != "plain"
            font = fonts.setdefault(size, ImageFont.truetype(FONT, size))
            runs = re.sub(r"\|T.*?\|t ?", "* ", f[1]); runs = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", runs)
            lines = []
            for para in runs.split("\\n"):
                cur = ""
                for word in para.split(" "):
                    test = (cur + " " + word) if cur else word
                    if wrap and w > 0 and font.getlength(test) > w and cur: lines.append(cur); cur = word
                    else: cur = test
                lines.append(cur)
            lh = size * 1.18; tall = lh * len(lines)
            if h > 0 and tall > h + size * .5: print("text overflows:", f[1][:60], file=sys.stderr)
            y0 = y if jv == "TOP" else y + (h - tall) / 2
            layer = Image.new("RGBA", canvas.size); d = ImageDraw.Draw(layer)
            for i, s in enumerate(lines):
                tw = font.getlength(s)
                if w > 0 and tw > w + 3: print("text too wide:", s[:60], round(tw / S), ">", round(w / S), file=sys.stderr)
                tx = x if jh == "LEFT" else x + w - tw if jh == "RIGHT" else x + (w - tw) / 2
                d.text((tx, y0 + i * lh), s, font=font, fill=tuple(int(c * 255) for c in (cr, cg, cb, ca)),
                       stroke_width=max(1, round(1.6 * S)) if outline else 0, stroke_fill=(0, 0, 0, int(ca * 255)))
            canvas.alpha_composite(layer)
    canvas.convert("RGB").save(sys.argv[2], quality=90)


main()
