"""Draws every texture in Media/. Run from the addon folder: python3 tools/make_media.py
Shapes are plain white with alpha; the addon tints them. Drawn large, then scaled down."""
import math
from PIL import Image, ImageDraw, ImageFilter

S = 8  # supersampling


def save(alpha, name, size, color=None):
    alpha = alpha.resize(size, Image.LANCZOS)
    img = Image.new("RGBA", size, (255, 255, 255, 0)) if color is None else color.resize(size, Image.LANCZOS)
    img.putalpha(alpha)
    img.save(f"Media/{name}.tga")


def canvas(size=64):
    img = Image.new("L", (size * S, size * S), 0)
    return img, ImageDraw.Draw(img)


def box(*v):
    return [x * S for x in v]


def rounded():
    img, d = canvas()
    d.rounded_rectangle(box(0, 0, 63.9, 63.9), 16 * S, fill=255)
    save(img, "Round", (64, 64))
    img, d = canvas()
    d.rounded_rectangle(box(0, 0, 63.9, 63.9), 16 * S, outline=255, width=2 * S)
    save(img, "Ring", (64, 64))
    img, d = canvas()
    d.rounded_rectangle(box(1, 1, 63, 63), 13 * S, fill=255)
    save(img, "Mask", (64, 64))
    img = Image.new("L", (128, 128), 0)
    ImageDraw.Draw(img).rounded_rectangle([30, 30, 97, 97], 14, fill=255)
    save(img.filter(ImageFilter.GaussianBlur(12)), "Shadow", (128, 128))


def icon(name, draw):
    img, d = canvas()
    draw(d)
    save(img, name, (64, 64))


def line(d, points, width=6, close=False):
    pts = [(x * S, y * S) for x, y in points]
    d.line(pts + (pts[:1] if close else []), fill=255, width=int(width * S), joint="curve")
    r = width * S / 2
    for x, y in pts:
        d.ellipse([x - r, y - r, x + r, y + r], fill=255)


def ring(d, x, y, r, width=6):
    d.ellipse(box(x - r, y - r, x + r, y + r), outline=255, width=int(width * S))


def dot(d, x, y, r, fill=255):
    d.ellipse(box(x - r, y - r, x + r, y + r), fill=fill)


def icons():
    icon("Close", lambda d: (line(d, [(18, 18), (46, 46)]), line(d, [(46, 18), (18, 46)])))
    icon("Plus", lambda d: (line(d, [(32, 14), (32, 50)]), line(d, [(14, 32), (50, 32)])))
    icon("Minus", lambda d: line(d, [(14, 32), (50, 32)]))
    icon("Up", lambda d: line(d, [(16, 40), (32, 24), (48, 40)]))
    icon("Down", lambda d: line(d, [(16, 24), (32, 40), (48, 24)]))
    icon("Check", lambda d: line(d, [(14, 34), (27, 46), (50, 20)], 7))
    icon("Info", lambda d: (ring(d, 32, 32, 25, 5), dot(d, 32, 20, 4), line(d, [(32, 31), (32, 45)], 6)))
    icon("Trash", lambda d: (line(d, [(14, 19), (50, 19)], 5), line(d, [(26, 11), (38, 11)], 5),
                             line(d, [(19, 20), (22, 52), (42, 52), (45, 20)], 5)))
    icon("Options", lambda d: (line(d, [(12, 22), (52, 22)], 5), dot(d, 40, 22, 9), dot(d, 40, 22, 4, 0),
                               line(d, [(12, 44), (52, 44)], 5), dot(d, 24, 44, 9), dot(d, 24, 44, 4, 0)))
    icon("Dot", lambda d: dot(d, 32, 32, 30))


def logo():
    """A countdown ring that is still running, around a drop of venom."""
    n = 128 * 4
    color = Image.new("RGBA", (n, n))
    d = ImageDraw.Draw(color)
    alpha = Image.new("L", (n, n), 0)
    a = ImageDraw.Draw(alpha)
    a.ellipse([8, 8, n - 8, n - 8], fill=255)
    d.rectangle([0, 0, n, n], fill=(26, 33, 42, 255))
    w = 52
    d.arc([44, 44, n - 44, n - 44], 0, 360, fill=(58, 71, 86, 255), width=w)
    d.arc([44, 44, n - 44, n - 44], -90, 180, fill=(166, 216, 110, 255), width=w)
    c, r, y = n / 2, 66, n / 2 + 34
    pts = [(c, y - 158)]
    for deg in range(-28, 209, 4):
        t = math.radians(deg)
        pts.append((c + r * math.cos(t), y + r * math.sin(t)))
    d.polygon(pts, fill=(237, 241, 245, 255))
    save(alpha, "Logo", (128, 128), color)


rounded()
icons()
logo()
