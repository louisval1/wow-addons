# Composite preview of the Blackjack table layout from the real addon art,
# Composite preview of the table layout from the addon art (python3 tools/table_preview.py Media out.jpg alliance).
# using the same positions as UI.lua. Not an in-game screenshot.
import math, sys
from PIL import Image, ImageDraw, ImageFont
M = sys.argv[1]; OUT = sys.argv[2]; THEME = sys.argv[3] if len(sys.argv) > 3 else "alliance"
S = 2
W, H = 880, 640
img = Image.new("RGBA", (W*S, H*S), (12, 12, 16, 255))
def load(p): return Image.open(M + "/" + p).convert("RGBA")
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
def font(sz): return ImageFont.truetype(FONT, int(sz*S))
def paste(im, cx, cy, w, h, crop=None, alpha=1.0, flip=False):
    if crop: im = im.crop(crop)
    im = im.resize((max(1,int(w*S)), max(1,int(h*S))), Image.LANCZOS)
    if alpha < 1:
        a = im.split()[3].point(lambda v: int(v*alpha)); im.putalpha(a)
    img.alpha_composite(im, (int(cx*S - w*S/2), int(cy*S - h*S/2)))
d = ImageDraw.Draw(img)
def text(s, cx, cy, sz, col=(255,255,255), pill=False):
    f = font(sz); bb = d.textbbox((0,0), s, font=f); tw, th = bb[2]-bb[0], bb[3]-bb[1]
    if pill:
        paste(load("lobby/input.blp"), cx, cy, tw/S + 22, 20)
    d.text((cx*S - tw/2, cy*S - th/2 - bb[1]), s, font=f, fill=col, stroke_width=S, stroke_fill=(0,0,0))
# room, console
paste(load(f"themes/{THEME}/room.blp"), W/2, 8 + (H-8-134)/2, W-16, H-8-134)
paste(load(f"themes/{THEME}/console.blp"), W/2, H-8-63, W-16, 126)
paste(load("title.blp"), W/2, 2+22, 320, 44)
text("Tsuda's table", W/2, 24, 15, (255, 214, 102))
# felt: centre of the felt in window coordinates
FX, FY = W/2, 67 + 195
paste(load(f"themes/{THEME}/table.blp"), FX, FY, 780, 390)
def at(x, y): return FX + x, FY - y
cards = load("cards.blp"); back = load("cardback_alliance.blp")
R, SU = "23456789TJQKA", "shdc"
def card(c, x, y, w=50, h=70):
    cx, cy = at(x, y)
    if c == "??": paste(back, cx, cy, w, h, crop=(0,0,234,330))
    else:
        r, s = R.index(c[0]), SU.index(c[1])
        paste(cards, cx, cy, w, h, crop=(r*156, s*220, (r+1)*156, (s+1)*220))
# shoe, tray, rules
for i in range(4): paste(back, *at(160+i*2, 118+i*2), 44, 62, crop=(0,0,234,330))
paste(load("chip_pile.blp"), *at(-160, 118), 58, 58)
text("BLACKJACK PAYS 3 TO 2  ·  DEALER STANDS ON SOFT 17  ·  BETS 10-500", *at(0, 168), 10, (255, 230, 150))
# dealer
dealer = ["9h", "??"]
for i, c in enumerate(dealer): card(c, (i - (len(dealer)-1)/2)*34, 124)
text("Dealer: 9", *at(0, 76), 13, (255, 237, 191), pill=True)
text("Tsuda's turn", *at(0, 54), 13, (255, 219, 140), pill=True)
text("Shoe sealed", *at(160, 72), 11, (216, 216, 216), pill=True)
def seatxy(i, n):
    th = 270
    if n > 1:
        span = min(140, 30*(n-1)); th = 270 + span*(0.5 - (i-1)/(n-1))
    a = math.radians(th); return 345*math.cos(a), 150*math.sin(a) - 12
players = [
  ("Bob Birch", 860, [["Ts","7d"]], "STANDS", 100, [""]),
  ("Cat Cedar", 455, [["As","Kd"]], "BLACKJACK!", 50, [""]),
  ("Tsuda", 640, [["8s","3c","Kd"], ["8d"]], "YOUR TURN  18s", 200, ["21 x2", ""]),
  ("Dan Dogwood", 1210, [["5c","4h"]], "WAITING", 25, [""]),
  ("Eve Elm", 300, [], "NEXT ROUND", 0, []),
]
n = len(players)
glow = load("glow.blp")
for i, (name, chips, hands, tag, bet, extra) in enumerate(players, 1):
    x, y = seatxy(i, n)
    ax, ay = x*0.86, y + 134
    nh = len(hands); s = 0.74 if nh > 1 else 1
    for hi, hc in enumerate(hands, 1):
        hx = ax + (hi - (nh+1)/2)*64
        if name == "Tsuda" and hi == 2: pass
        if name == "Tsuda" and hi == 1:
            paste(glow, *at(hx, ay+6), 130*s, 150*s, alpha=0.8)
        for ci, c in enumerate(hc, 1):
            cx = hx + ((ci-1) - (len(hc)-1)/2)*16*s; cy = ay + (ci-1)*6*s
            card(c, cx, cy, 50*s, 70*s)
        tot = {"Ts7d":"17","AsKd":"Blackjack","8s3cKd":"21 x2","8d":"8","5c4h":"9"}["".join(hc)]
        top = ay + 70*s/2 + (len(hc)-1)*6*s + 10
        text(tot, *at(hx, top), 11, (255, 242, 204), pill=True)
    if bet:
        bx, by = x*0.93 - 14, y + 78
        paste(load("chip_stack.blp"), *at(bx+14, by), 28, 28)
        text(f"{bet}", *at(bx+40, by), 12)
    cx, cy = at(x, y)
    if tag.startswith("YOUR"): paste(glow, cx, cy-24, 104, 104, alpha=0.9)
    # portrait placeholder + ring
    pc = Image.new("RGBA", (56*S, 56*S), (0,0,0,0)); ImageDraw.Draw(pc).ellipse((0,0,56*S-1,56*S-1), fill=(90,70,60,255))
    img.alpha_composite(pc, (int((cx-28)*S), int((cy-24-28)*S)))
    paste(load("ring.blp"), cx, cy-24, 74, 74)
    paste(load("plate.blp"), cx, cy+20, 134, 34)
    text(name, cx, cy+13, 12)
    text(f"{chips:,}", cx, cy+27, 12, (255, 214, 51))
    tg = load("tag.blp")
    paste(tg, cx, cy+46, 128, 17)
    text(tag, cx, cy+46, 10)
# console buttons (your turn)
def btn(label, x, w, h, col):
    b = load(f"themes/{THEME}/btn_{col}.blp")
    cx, cy = 8 + x + w/2, H - 8 - 20 - h/2
    paste(b, cx, cy, w, h); text(label, cx, cy, 15 if h >= 36 else 11)
btn("HIT", 330, 120, 46, "green"); btn("STAND", 458, 120, 46, "red")
btn("DOUBLE 200", 586, 120, 46, "orange"); btn("SPLIT", 714, 100, 46, "gray")
text("Sit out      Rebet automatically", 120, H - 145, 12, (255, 237, 204))
img = img.convert("RGB")
img.save(OUT, quality=90)
print("saved", OUT)
