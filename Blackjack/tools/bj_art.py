# Builds the blackjack table art in Media from the Codex sources in
# art-source (or ART_SRC):
#   bj_table   table A ("Royal blue and marble"), with its chip tray filled
#              using the chip columns Codex painted into table C's tray
#   bj_console the console along the bottom of the window
#   bj_icons   4x2 action icons: Hit, Stand, Double, Split /
#              Surrender, Insurance, Rebet, Clear
#   bj_chips   five round chips in a row, padded to 2048x256
#   bj_spot    gold betting ring for each seat's spot on the felt
#   bj_bubble  the dealer's speech bubble (tail at the bottom left)
#   bj_sidebets  Perfect Pairs and 21+3 side-bet spots, two 512 cells
# Writes .tga; run tools/blp.py Media afterwards and delete the .tga files.
import os, sys
from PIL import Image, ImageChops, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.environ.get("ART_SRC", os.path.join(HERE, "..", "art-source"))
OUT = os.path.join(HERE, "..", "Media")


def src(name):
    return Image.open(os.path.join(SRC, name)).convert("RGBA")


def fill_tray(table, c_empty, c_full):
    diff = ImageChops.difference(c_empty.convert("RGB"), c_full.convert("RGB")).convert("L")
    mask = diff.point(lambda v: 255 if v > 18 else 0).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(0.8))
    cx0, cx1, cy0, cy1 = 683, 1093, 20, 101          # table C's tray
    slots = [(601, 665), (666, 720), (721, 774), (776, 829), (831, 884),
             (886, 938), (941, 993), (995, 1048), (1050, 1103), (1105, 1169)]   # table A's slots
    ay0, ay1 = 46, 118
    sw = (cx1 - cx0) / 10
    for k, (ax0, ax1) in enumerate(slots):
        box = (int(cx0 + k * sw), cy0, int(cx0 + (k + 1) * sw), cy1)
        col, m = c_full.crop(box), mask.crop(box)
        bb = m.getbbox()
        if not bb:
            continue
        col, m = col.crop(bb), m.crop(bb)
        w = (ax1 - ax0) - 14
        h = min(int(col.height * w / col.width), ay1 - ay0 - 4)
        col, m = col.resize((w, h), Image.LANCZOS), m.resize((w, h), Image.LANCZOS)
        col.putalpha(m)
        sh = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        sh.putalpha(m.point(lambda v: v // 2).filter(ImageFilter.GaussianBlur(3)))
        x, y = (ax0 + ax1) // 2 - w // 2, (ay0 + ay1) // 2 - h // 2 + 2
        table.alpha_composite(sh, (x + 2, y + 3))
        table.alpha_composite(col, (x, y))
    return table


table = fill_tray(src("bj_table_a.png"), src("bj_table_c.png"), src("bj_table_c_chips.png"))
table.resize((2048, 1024), Image.LANCZOS).save(os.path.join(OUT, "bj_table.tga"))
src("bj_console.png").resize((2048, 256), Image.LANCZOS).save(os.path.join(OUT, "bj_console.tga"))
src("bj_icons.png").save(os.path.join(OUT, "bj_icons.tga"))
chips = Image.new("RGBA", (2048, 256), (0, 0, 0, 0))
chips.alpha_composite(src("bj_chips.png"), (0, 0))
chips.save(os.path.join(OUT, "bj_chips.tga"))
for name in ("bj_spot", "bj_bubble", "bj_sidebets"):
    src(name + ".png").save(os.path.join(OUT, name + ".tga"))
print("wrote bj_table, bj_console, bj_icons, bj_chips")
