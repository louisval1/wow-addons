# Cuts the empty level plaque out of Panel with its scenery corners made
# transparent, so it can be reused as a button or message banner anywhere.
#   python3 tools/plaque.py PANEL_IMAGE OUT.tga
# The plaque spans x 79-273, y 113-180 of the 1122 x 1402 painted plate.
import sys
from PIL import Image, ImageDraw, ImageFilter

X0, Y0, W, H = 79, 113, 194, 67
OUTLINE = [(21, 2), (173, 2), (176, 8), (189, 17), (192, 19), (192, 48), (189, 50), (176, 58),
           (173, 64.5), (21, 64.5), (18, 58), (5, 50), (2, 48), (2, 19), (5, 17), (18, 8)]


def main():
    panel = Image.open(sys.argv[1]).convert("RGBA")
    pw, ph = panel.size
    box = (X0 / 1122 * pw, Y0 / 1402 * ph, (X0 + W) / 1122 * pw, (Y0 + H) / 1402 * ph)
    out_w, out_h = 512, 256
    plate = panel.resize((pw, ph)).crop(tuple(round(v) for v in box)).resize((out_w, out_h), Image.LANCZOS)
    k = 4
    mask = Image.new("L", (out_w * k, out_h * k), 0)
    sx, sy = out_w * k / W, out_h * k / H
    ImageDraw.Draw(mask).polygon([(x * sx, y * sy) for x, y in OUTLINE], fill=255)
    mask = mask.resize((out_w, out_h), Image.LANCZOS).filter(ImageFilter.GaussianBlur(0.6))
    plate.putalpha(mask)
    plate.save(sys.argv[2])


if __name__ == "__main__":
    main()
