# Composite preview of the Blackjack table window from the addon's own
# textures, with the same positions as UI.lua (not an in-game screenshot;
# the 3D dealer is only marked by a box).
#   python3 tools/table_preview.py OUT.jpg [play|bet] [theme]
import math, os, sys
from PIL import Image, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__))
M = os.path.join(HERE, "..", "Media")
OUT = sys.argv[1]; MODE = sys.argv[2] if len(sys.argv) > 2 else "play"; THEME = sys.argv[3] if len(sys.argv) > 3 else "alliance"
S = 2
W, H = 880, 700
img = Image.new("RGBA", (W * S, H * S), (12, 12, 16, 255))
_cache = {}
def load(p):
    if p not in _cache: _cache[p] = Image.open(os.path.join(M, p)).convert("RGBA")
    return _cache[p]
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
def font(sz): return ImageFont.truetype(FONT, int(sz * S))
def paste(im, cx, cy, w, h, crop=None, alpha=1.0):
    if crop: im = im.crop(crop)
    im = im.resize((max(1, int(w * S)), max(1, int(h * S))), Image.LANCZOS)
    if alpha < 1:
        im.putalpha(im.split()[3].point(lambda v: int(v * alpha)))
    img.alpha_composite(im, (int(cx * S - w * S / 2), int(cy * S - h * S / 2)))
d = ImageDraw.Draw(img)
def text(s, cx, cy, sz, col=(255, 255, 255), pill=False, left=False):
    f = font(sz); bb = d.textbbox((0, 0), s, font=f); tw, th = bb[2] - bb[0], bb[3] - bb[1]
    if left: cx = cx + tw / S / 2 + 11
    if pill: paste(load("lobby/input.blp"), cx, cy, tw / S + 22, 20)
    d.text((cx * S - tw / 2, cy * S - th / 2 - bb[1]), s, font=f, fill=col, stroke_width=S, stroke_fill=(0, 0, 0))
room = "stone.blp" if THEME == "tavern" else f"themes/{THEME}/room.blp"
paste(load(room), W / 2, 8 + (H - 8 - 134) / 2, W - 16, H - 8 - 134)
# 3D dealer: the model frame is 300x320 from 44 px below the top; the table
# hides all but the head and chest, which is what this box marks
ov = Image.new("RGBA", (110 * S, 104 * S), (0, 0, 0, 0))
ImageDraw.Draw(ov).rounded_rectangle((0, 0, 110 * S - 1, 104 * S - 1), 12 * S, fill=(255, 255, 255, 35), outline=(255, 220, 140, 200), width=S)
img.alpha_composite(ov, (int((W / 2 - 55) * S), int(48 * S)))
text("3D dealer", W / 2, 100, 10, (255, 230, 170))
paste(load("bj_bubble.blp"), W / 2 + 84 + 95, 44 + 42, 190, 84)
f = font(12); say = "Hit or stand, Tsuda?" if MODE == "play" else "Place your bets!"
bb = d.textbbox((0, 0), say, font=f)
d.text(((W / 2 + 84 + 95) * S - (bb[2] - bb[0]) / 2, (44 + 34) * S - (bb[3] - bb[1]) / 2 - bb[1]), say, font=f, fill=(60, 35, 10))
paste(load("bj_console.blp"), W / 2, H - 8 - 63, W - 16, 126)
paste(load("title.blp"), W / 2, 2 + 22, 320, 44)
text("Tsuda's table", W / 2, 24, 15, (255, 214, 102))
FX, FY = W / 2, 127 + 195            # centre of UI.felt
def at(x, y): return FX + x, FY - y
paste(load("bj_table.blp"), *at(0, -5), 620, 310)
cards = load("cards.blp"); back = load("cardback_alliance.blp")
R, SU = "23456789TJQKA", "shdc"
CW, CH = 42, 59
def card(c, x, y, w=CW, h=CH):
    cx, cy = at(x, y)
    if c == "??": paste(back, cx, cy, w, h, crop=(0, 0, 234, 330))
    else:
        r, s = R.index(c[0]), SU.index(c[1])
        paste(cards, cx, cy, w, h, crop=(r * 156, s * 220, (r + 1) * 156, (s + 1) * 220))
for i in range(4): paste(back, *at(98 + i * 2, 76 + i * 2), 32, 45, crop=(0, 0, 234, 330))
dealer = ["9h", "??"] if MODE == "play" else []
for i, c in enumerate(dealer): card(c, (i - (len(dealer) - 1) / 2) * 26, 68)
if dealer:
    f = font(12); tw = d.textbbox((0, 0), "Dealer: 9", font=f)[2] / S
    text("Dealer: 9", *at(-(len(dealer) - 1) * 13 - CW / 2 - 22 - tw / 2 - 11, 68), 12, (255, 237, 191), pill=True)
text("Tsuda's turn" if MODE == "play" else "Place your bets  ·  12s", *at(-250, 236), 12, (255, 219, 140), pill=True)
if MODE == "play":
    text("Shoe sealed", *at(-250, 210), 10, (216, 216, 216), pill=True)
else:
    text("Bets 10 to 500", *at(-250, 210), 10, (255, 230, 153), pill=True)
    text("Dealer stands on soft 17", *at(-250, 184), 10, (255, 230, 153), pill=True)
# the six fixed slots (UI.SLOTS in UI.lua)
SLOTS = [((279, -3), (362, -13), "right"), ((191, -101), (288, -135), "right"), ((78, -151), (80, -193), "right"),
         ((-78, -151), (-80, -193), "left"), ((-191, -101), (-288, -135), "left"), ((-279, -3), (-362, -13), "left")]
HANDS = [(178, 46), (120, -8), (53, -33), (-53, -33), (-120, -8), (-178, 46)]
def geo(slot):
    (rx, ry), (x, y), side = SLOTS[slot - 1]
    dx, dy = 0 - rx, 120 - ry; l = math.hypot(dx, dy); ux, uy = dx / l, dy / l
    sx, sy = rx + ux * 57, ry + uy * 57
    hx, hy = HANDS[slot - 1]
    return dict(x=x, y=y, side=side, ux=ux, uy=uy, sx=sx, sy=sy, hx=hx, hy=hy)
ORDER = [3, 4, 2, 5, 1, 6]
# name, chips, hands, tag, bet, side bets (pp, t3)
players = [
    ("Tsuda", 640, [["8s", "3c", "Kd"], ["8d"]], "YOUR TURN  18s", 200, (10, 0)),
    ("Bob Birch", 860, [["Ts", "7d"]], "STANDS", 100, (0, 0)),
    ("Cat Cedar", 455, [["As", "Kd"]], "BLACKJACK!", 50, (0, 10)),
    ("Dan Dogwood", 1210, [["5c", "4h"]], "WAITING", 25, (0, 0)),
    ("Eve Elm", 300, [["Ts", "7d"]], "STANDS", 20, (0, 0)),
]
if MODE == "bet":
    players = [("Tsuda", 640, [], "BETTING...", 0, (0, 0)), ("Bob Birch", 860, [], "BET IN", 100, (0, 0)),
               ("Cat Cedar", 455, [], "BETTING...", 0, (0, 0)), ("Dan Dogwood", 1210, [], "BET IN", 25, (10, 10)),
               ("Eve Elm", 300, [], "SITTING OUT", 0, (0, 0))]
glow = load("glow.blp"); spot = load("bj_spot.blp"); sides = load("bj_sidebets.blp"); stack = load("chip_stack.blp")
totals = {"Ts7d": "17", "AsKd": "Blackjack", "8s3cKd": "21 x2", "8d": "8", "5c4h": "9"}
def seat(g, name, chips, tag, alpha=1.0, active=False):
    k = -1 if g["side"] == "left" else 1
    cx, cy = at(g["x"], g["y"])
    px = cx - 46 * k
    if active: paste(glow, px, cy, 86, 86, alpha=0.9)
    if name:
        pc = Image.new("RGBA", (48 * S, 48 * S), (0, 0, 0, 0)); ImageDraw.Draw(pc).ellipse((0, 0, 48 * S - 1, 48 * S - 1), fill=(90, 70, 60, 255))
        img.alpha_composite(pc, (int((px - 24) * S), int((cy - 24) * S)))
    paste(load("plate.blp"), cx + 20 * k, cy - 8, 100, 32, alpha=alpha)
    paste(load("ring.blp"), px, cy, 64, 64, alpha=alpha)
    if name:
        text(name, cx + 20 * k, cy - 15, 11)
        text(f"{chips:,}", cx + 20 * k, cy - 1, 11, (255, 214, 51))
        paste(load("tag.blp"), cx + 20 * k, cy + 17, 98, 15)
        text(tag, cx + 20 * k, cy + 17, 9)
    else:
        text("Open seat", cx + 20 * k, cy - 8, 11, (190, 190, 190))
for i, slot in enumerate(ORDER):
    g = geo(slot)
    pl = players[i] if i < len(players) else None
    paste(spot, *at(g["sx"], g["sy"]), 54, 54, alpha=0.95 if pl else 0.4)
    if not pl:
        seat(g, None, 0, "", alpha=0.55)
        continue
    name, chips, hands, tag, bet, (pp, t3) = pl
    mine = name == "Tsuda" and MODE == "bet"
    for kk, (kind, amt, sgn) in enumerate((("pp", pp, 1), ("t3", t3, -1))):
        if mine or amt:
            bx, by = g["sx"] - g["uy"] * 37 * sgn, g["sy"] + g["ux"] * 37 * sgn
            paste(sides, *at(bx, by), 28, 28, crop=(kk * 512, 0, (kk + 1) * 512, 512))
            if amt: paste(stack, *at(bx + 8, by - 8), 16, 16)
    nh = len(hands); s = 0.76 if nh > 1 else 1
    for hi, hc in enumerate(hands, 1):
        hx = g["hx"] + (hi - (nh + 1) / 2) * 48
        if name == "Tsuda" and hi == 1: paste(glow, *at(hx, g["hy"] + 6), 130 * s, 150 * s, alpha=0.8)
        for ci, c in enumerate(hc, 1):
            card(c, hx + ((ci - 1) - (len(hc) - 1) / 2) * 16 * s, g["hy"] + (ci - 1) * 6 * s, CW * s, CH * s)
        top = g["hy"] + CH * s / 2 + (len(hc) - 1) * 6 * s + 10
        text(totals["".join(hc)], *at(hx, top), 11, (255, 242, 204), pill=True)
    if bet:
        paste(stack, *at(g["sx"], g["sy"]), 34, 34)
        text(f"{bet}", *at(g["sx"], g["sy"]), 12)
    seat(g, name, chips, tag, active=tag.startswith("YOUR"))
icons = load("bj_icons.blp"); chipsT = load("bj_chips.blp")
def icon(k, cx, cy, sz):
    k -= 1; c, r = k % 4, k // 4
    paste(icons, cx, cy, sz, sz, crop=(c * 256, r * 256, (c + 1) * 256, (r + 1) * 256))
btnroot = "" if THEME == "tavern" else f"themes/{THEME}/"
def btn(label, left, bottom, w, h, col, ic=None, isz=38, sz=15):
    cx, cy = 8 + left + w / 2, H - 8 - bottom - h / 2
    paste(load(f"{btnroot}btn_{col}.blp"), cx, cy, w, h)
    if ic: icon(ic, cx - w / 2 + 8 + isz / 2, cy, isz)
    text(label, cx + ((isz + 8) / 2 if ic else 0), cy, sz)
    return cx, cy
if MODE == "play":
    cx, cy = btn("HIT", 336, 16, 92, 50, "green", 1, 30, 13)
    btn("STAND", 434, 16, 92, 50, "red", 2, 30, 13)
    btn("DOUBLE", 532, 16, 110, 50, "orange", 3, 30, 13); btn("SPLIT", 648, 16, 92, 50, "gray", 4, 30, 13)
    btn("Surrender", 622, 76, 118, 30, "gray", 5, 24, 11)
else:
    for k, amt in enumerate([10, 50, 250, 500]):
        cx, cy = 8 + 360 + k * 62, H - 8 - 126 + 38
        paste(chipsT, cx, cy, 48, 48, crop=(k * 256, 0, (k + 1) * 256, 256))
        text(str(amt), cx, cy, 12, (25, 30, 75) if k == 0 else (255, 255, 255))
    paste(load("lobby/input.blp"), 8 + 638, H - 8 - 126 + 38, 116, 32); text("100", 8 + 638, H - 8 - 126 + 38, 16)
    cx, cy = 8 + 722, H - 8 - 126 + 38
    paste(load(f"{btnroot}btn_gray.blp"), cx, cy, 36, 34); icon(8, cx, cy, 26)
    btn("REBET", 336, 16, 140, 50, "green", 7, 36); btn("PLACE BET 100", 484, 16, 256, 50, "orange")
# host column
for label, cy in (("Deal now", H - 8 - 126 + 38), ("Pause", H - 8 - 41)):
    paste(load("lobby/input.blp"), 8 + 798, cy, 96, 34); text(label, 8 + 798, cy, 12, (255, 220, 150))
x = 8 + 30
for label, on in (("Sit out", False), ("Auto rebet", False), ("Hints", True)):
    d.rectangle((x * S, (H - 8 - 30) * S, (x + 18) * S, (H - 8 - 12) * S), fill=(20, 20, 24), outline=(200, 170, 90), width=S)
    if on: d.line(((x + 4) * S, (H - 8 - 21) * S, (x + 8) * S, (H - 8 - 16) * S, (x + 15) * S, (H - 8 - 27) * S), fill=(255, 210, 60), width=2 * S)
    f = font(11); tw = d.textbbox((0, 0), label, font=f)[2] / S
    text(label, x + 22 + tw / 2, H - 8 - 21, 11, (255, 237, 204))
    x += 22 + tw + 12
img.convert("RGB").save(OUT, quality=90)
print("saved", OUT)
