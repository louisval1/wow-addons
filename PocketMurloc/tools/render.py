# Draws a layout dumped by tests/wowmock.lua (mock.dump) into a picture, so
# the real addon code can be looked at without the game client.
#
#   python3 tools/render.py layout.txt OUT.jpg [ADDON_DIR] [WIDTH HEIGHT]
#
# Textures are read from ADDON_DIR (.blp or .tga). Text uses a stand-in
# font, so widths are close to, but not exactly, the game's Friz Quadrata.
import os
import sys

from PIL import Image, ImageDraw, ImageFont

SCALE = 2
FONT = "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"
_cache = {}


def texture(folder, name):
    if name not in _cache:
        im = None
        for ext in (".blp", ".tga", ".png"):
            path = os.path.join(folder, name + ext)
            if os.path.exists(path):
                im = Image.open(path).convert("RGBA")
                break
        if im is None and name.isdigit():
            # a game icon file id (bag items): stand-in square
            from PIL import ImageDraw
            im = Image.new("RGBA", (64, 64), (40, 70, 110, 255))
            d = ImageDraw.Draw(im)
            d.rectangle([0, 0, 63, 63], outline=(200, 170, 90, 255), width=4)
            d.ellipse([14, 22, 46, 42], fill=(150, 200, 230, 255))
            d.polygon([(44, 32), (56, 22), (56, 42)], fill=(150, 200, 230, 255))
        if im is None and name == "UI-StatusBar":
            im = Image.new("RGBA", (64, 16), (235, 235, 235, 255))
        _cache[name] = im
    return _cache[name]


def draw_texture(canvas, folder, f):
    name = f[0]
    x, y, w, h = (float(v) * SCALE for v in f[1:5])
    l, r, t, b = (float(v) for v in f[5:9])
    cr, cg, cb, ca = (float(v) for v in f[9:13])
    rot = float(f[13]) if len(f) > 13 else 0
    clip = [float(v) * SCALE for v in f[14:18]] if len(f) > 17 else None
    if w < 1 or h < 1 or ca <= 0.01:
        return
    if name == "SOLID":
        src = Image.new("RGBA", (4, 4), (255, 255, 255, 255))
        l, r, t, b = 0, 1, 0, 1
    else:
        src = texture(folder, name)
        if src is None:
            return
    sw, sh = src.size
    flip = l > r
    if flip:
        l, r = r, l
    box = (int(round(l * sw)), int(round(t * sh)), max(int(round(l * sw)) + 1, int(round(r * sw))),
           max(int(round(t * sh)) + 1, int(round(b * sh))))
    part = src.crop(box)
    if flip:
        part = part.transpose(Image.FLIP_LEFT_RIGHT)
    part = part.resize((max(1, int(round(w))), max(1, int(round(h)))), Image.LANCZOS)
    if (cr, cg, cb, ca) != (1, 1, 1, 1):
        px = part.split()
        mul = [px[0].point(lambda v: v * cr), px[1].point(lambda v: v * cg),
               px[2].point(lambda v: v * cb), px[3].point(lambda v: v * ca)]
        part = Image.merge("RGBA", mul)
    px, py = int(round(x)), int(round(y))
    if abs(rot) > 1e-3:
        import math
        part = part.rotate(math.degrees(rot), resample=Image.BICUBIC, expand=True)
        px -= (part.size[0] - int(round(w))) // 2
        py -= (part.size[1] - int(round(h))) // 2
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    layer.paste(part, (px, py))
    if clip:
        mask = Image.new("L", canvas.size, 0)
        ImageDraw.Draw(mask).rectangle([clip[0], clip[1], clip[2] - 1, clip[3] - 1], fill=255)
        layer.putalpha(Image.composite(layer.getchannel("A"), mask, mask))
    canvas.alpha_composite(layer)


def draw_text(canvas, f):
    import re
    text = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", f[0])
    x, y, w, h = (float(v) * SCALE for v in f[1:5])
    size = int(f[5])
    cr, cg, cb, ca = (float(v) for v in f[6:10])
    jh, jv = f[10], f[11]
    wrap = len(f) > 12 and f[12] == "wrap"
    outline = not (len(f) > 13 and f[13] == "plain")
    font = ImageFont.truetype(FONT, size * SCALE)
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    asc, desc = font.getmetrics()
    th = asc + desc
    fill = (int(cr * 255), int(cg * 255), int(cb * 255), int(ca * 255))
    # Wrap like the client does when a width is set.
    lines = []
    for para in text.split("\\n"):
        words, cur = para.split(" "), ""
        for wd in words:
            test = (cur + " " + wd).strip()
            if wrap and w > 0 and d.textlength(test, font=font) > w and cur:
                lines.append(cur); cur = wd
            else:
                cur = test
        lines.append(cur)
    lh = th * 1.05
    if len(lines) > 1:
        ty0 = y
    else:
        ty0 = y if jv == "TOP" else y + h - th if jv == "BOTTOM" else y + (h - th) / 2
    for i, line in enumerate(lines):
        tw = d.textlength(line, font=font)
        tx = x if jh == "LEFT" else x + w - tw if jh == "RIGHT" else x + (w - tw) / 2
        if outline:
            d.text((tx, ty0 + i * lh), line, font=font, fill=fill, stroke_width=max(1, SCALE), stroke_fill=(0, 0, 0, int(ca * 255)))
        else:
            d.text((tx, ty0 + i * lh), line, font=font, fill=fill)
    canvas.alpha_composite(layer)


def main():
    layout, out = sys.argv[1], sys.argv[2]
    folder = sys.argv[3] if len(sys.argv) > 3 else "."
    width = int(sys.argv[4]) if len(sys.argv) > 4 else 561
    height = int(sys.argv[5]) if len(sys.argv) > 5 else 701
    canvas = Image.new("RGBA", (width * SCALE, height * SCALE), (24, 26, 30, 255))
    for line in open(layout, encoding="utf-8"):
        f = line.rstrip("\n").split("\t")
        if f[0] == "T":
            draw_texture(canvas, folder, f[1:])
        elif f[0] == "F":
            draw_text(canvas, f[1:])
    canvas.convert("RGB").save(out, quality=88)


if __name__ == "__main__":
    main()
