"""Stacks the 16 Codex reaction loops into art-source/emotes_anim.png.

python emotes_anim.py art-source/emotes_anim_src art-source/emotes_anim.png
1024x4096: row n = reaction n, 4 frames of 256 left to right, frame 1 = the still in emotes2.png.
"""
import os
import sys
from PIL import Image


def main(src, dst):
    sheet = Image.new("RGBA", (1024, 4096), (0, 0, 0, 0))
    for n in range(1, 17):
        strip = Image.open(os.path.join(src, "anim_%02d.png" % n)).convert("RGBA")
        assert strip.size == (1024, 256), (n, strip.size)
        for k in range(4):
            bb = strip.crop((k * 256, 0, (k + 1) * 256, 256)).getchannel("A").getbbox()
            assert bb and min(bb[:2]) >= 4 and max(bb[2:]) <= 252, (n, k + 1, bb)
        sheet.paste(strip, (0, (n - 1) * 256))
    sheet.save(dst)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
