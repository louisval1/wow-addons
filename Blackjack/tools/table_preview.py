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
# 3D dealer box (model frame: 240x128, 50 px from the top)
ov = Image.new("RGBA", (240 * S, 128 * S), (0, 0, 0, 0))
ImageDraw.Draw(ov).rounded_rectangle((0, 0, 240 * S - 1, 128 * S - 1), 12 * S, fill=(255, 255, 255, 35), outline=(255, 220, 140, 200), width=S)
img.alpha_composite(ov, (int((W / 2 - 120) * S), int(50 * S)))
text("3D dealer (innkeeper)", W / 2, 110, 11, (255, 230, 170))
paste(load("bj_bubble.blp"), W / 2 + 62 + 105, 40 + 46, 210, 92)
text("Place your bets!", W / 2 + 62 + 105, 40 + 40, 13, (60, 35, 10))
paste(load("bj_console.blp"), W / 2, H - 8 - 63, W - 16, 126)
paste(load("title.blp"), W / 2, 2 + 22, 320, 44)
text("Tsuda's table", W / 2, 24, 15, (255, 214, 102))
FX, FY = W / 2, 127 + 195            # centre of UI.felt
def at(x, y): return FX + x, FY - y
paste(load("bj_table.blp"), *at(0, -15), 660, 330)
cards = load("cards.blp"); back = load("cardback_alliance.blp")
R, SU = "23456789TJQKA", "shdc"
def card(c, x, y, w=45, h=63):
    cx, cy = at(x, y)
    if c == "??": paste(back, cx, cy, w, h, crop=(0, 0, 234, 330))
    else:
        r, s = R.index(c[0]), SU.index(c[1])
        paste(cards, cx, cy, w, h, crop=(r * 156, s * 220, (r + 1) * 156, (s + 1) * 220))
for i in range(4): paste(back, *at(240 + i * 2, 86 + i * 2), 40, 56, crop=(0, 0, 234, 330))
dealer = ["9h", "??"] if MODE == "play" else []
for i, c in enumerate(dealer): card(c, (i - (len(dealer) - 1) / 2) * 30, 68)
text("Dealer: 9" if dealer else "Dealer", *at((max(1, len(dealer)) - 1) * 15 + 22.5 + 22, 68), 12, (255, 237, 191), pill=True, left=True)
text("Tsuda's turn" if MODE == "play" else "Place your bets  ·  12s", *at(-250, 236), 12, (255, 219, 140), pill=True)
if MODE == "play":
    text("Shoe sealed", *at(-250, 210), 10, (216, 216, 216), pill=True)
else:
    text("Bets 10 to 500", *at(-250, 210), 10, (255, 230, 153), pill=True)
    text("Dealer stands on soft 17", *at(-250, 184), 10, (255, 230, 153), pill=True)
def seatxy(i, n):
    th = 270
    if n > 1:
        span = min(124, 25 * (n - 1)); th = 270 + span * (0.5 - (i - 1) / (n - 1))
    a = math.radians(th)
    return 372 * math.cos(a), 144 + 350 * math.sin(a)
def toward(x, y, dist=144):
    dx, dy = 0 - x, 120 - y; l = math.hypot(dx, dy); return x + dx / l * dist, y + dy / l * dist, dx / l, dy / l
def slot_order(n):
    mid = (n + 1) / 2
    return sorted(range(1, n + 1), key=lambda a: (abs(a - mid), a))
players = [
    ("Bob Birch", 860, [["Ts", "7d"]], "STANDS", 100),
    ("Cat Cedar", 455, [["As", "Kd"]], "BLACKJACK!", 50),
    ("Tsuda", 640, [["8s", "3c", "Kd"], ["8d"]], "YOUR TURN  18s", 200),
    ("Dan Dogwood", 1210, [["5c", "4h"]], "WAITING", 25),
    ("Eve Elm", 300, [], "NEXT ROUND", 0),
]
if MODE == "bet":
    players = [(n, c, [], t, b) for n, c, h, t, b in
               [("Bob Birch", 860, 0, "BET IN", 100), ("Cat Cedar", 455, 0, "BETTING...", 0), ("Tsuda", 640, 0, "BETTING...", 0),
                ("Dan Dogwood", 1210, 0, "BET IN", 25), ("Eve Elm", 300, 0, "SITTING OUT", 0)]]
n = 6
order = slot_order(n)
glow = load("glow.blp")
spot = load("bj_spot.blp"); sides = load("bj_sidebets.blp")
for slot in range(1, n + 1):
    x, y = seatxy(slot, n)
    sx, sy, ux, uy = toward(x, y, 82)
    used = order.index(slot) < len(players)
    paste(spot, *at(sx, sy), 54, 54, alpha=0.95 if used else 0.45)
    for k, sgn in ((0, 1), (1, -1)):
        paste(sides, *at(sx - uy * 38 * sgn, sy + ux * 38 * sgn), 30, 30, crop=(k * 512, 0, (k + 1) * 512, 512), alpha=1 if used else 0.45)
    if not used:
        cx, cy = at(x, y)
        paste(load("plate.blp"), cx + 22, cy - 8, 112, 32, alpha=0.4)
        paste(load("ring.blp"), cx - 52, cy, 64, 64, alpha=0.4)
        text("Open seat", cx + 22, cy - 8, 11, (150, 150, 150))
totals = {"Ts7d": "17", "AsKd": "Blackjack", "8s3cKd": "21 x2", "8d": "8", "5c4h": "9"}
for i, (name, chips, hands, tag, bet) in enumerate(players, 1):
    x, y = seatxy(order[i - 1], n)
    ax, ay, _, _ = toward(x, y)
    nh = len(hands); s = 0.76 if nh > 1 else 1
    for hi, hc in enumerate(hands, 1):
        hx = ax + (hi - (nh + 1) / 2) * 56
        if name == "Tsuda" and hi == 1: paste(glow, *at(hx, ay + 6), 130 * s, 150 * s, alpha=0.8)
        for ci, c in enumerate(hc, 1):
            card(c, hx + ((ci - 1) - (len(hc) - 1) / 2) * 16 * s, ay + (ci - 1) * 6 * s, 45 * s, 63 * s)
        top = ay + 63 * s / 2 + (len(hc) - 1) * 6 * s + 10
        text(totals["".join(hc)], *at(hx, top), 11, (255, 242, 204), pill=True)
    if bet:
        bx, by, _, _ = toward(x, y, 82); bx -= 14
        paste(load("chip_stack.blp"), *at(bx + 14, by), 28, 28)
        text(f"{bet}", *at(bx + 40, by), 12)
    cx, cy = at(x, y)
    px = cx - 52
    if tag.startswith("YOUR"): paste(glow, px, cy, 86, 86, alpha=0.9)
    pc = Image.new("RGBA", (48 * S, 48 * S), (0, 0, 0, 0)); ImageDraw.Draw(pc).ellipse((0, 0, 48 * S - 1, 48 * S - 1), fill=(90, 70, 60, 255))
    img.alpha_composite(pc, (int((px - 24) * S), int((cy - 24) * S)))
    paste(load("plate.blp"), cx + 22, cy - 8, 112, 32)
    paste(load("ring.blp"), px, cy, 64, 64)
    text(name, cx + 22, cy - 15, 11)
    text(f"{chips:,}", cx + 22, cy - 1, 11, (255, 214, 51))
    paste(load("tag.blp"), cx + 22, cy + 17, 108, 15)
    text(tag, cx + 22, cy + 17, 9)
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
text("[ ] Sit out   [ ] Auto rebet   [x] Hints", 170, H - 8 - 19, 11, (255, 237, 204))
img.convert("RGB").save(OUT, quality=90)
print("saved", OUT)
