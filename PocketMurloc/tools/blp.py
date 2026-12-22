# Convert the addon's TGA textures to BLP2 (DXT compressed, with mipmaps),
# WoW's own texture format: about 4-8x smaller on disk than 32-bit TGA.
#
#   python3 tools/blp.py Media            converts every .tga under Media
#
# Opaque images use DXT1, images with transparency use DXT5. ImageMagick
# does the DXT encoding (into a DDS); this script repacks the DDS mip levels
# into a BLP2 file. Pillow can read the result back, which is the check.
import os, struct, subprocess, sys, tempfile
import numpy as np
from PIL import Image


def mip_count(w, h):
    n = 1
    while w > 1 or h > 1:
        w, h = max(1, w // 2), max(1, h // 2)
        n += 1
    return n


def to_blp(src, dst):
    im = Image.open(src).convert("RGBA")
    w, h = im.size
    assert w & (w - 1) == 0 and h & (h - 1) == 0, f"{src}: size must be a power of two"
    opaque = bool((np.array(im)[..., 3] == 255).all())
    fmt = "dxt1" if opaque else "dxt5"
    block = 8 if opaque else 16
    mips = min(16, mip_count(w, h))
    with tempfile.TemporaryDirectory() as tmp:
        png, dds = os.path.join(tmp, "in.png"), os.path.join(tmp, "out.dds")
        (im.convert("RGB") if opaque else im).save(png)
        subprocess.run(["convert", png, "-define", f"dds:compression={fmt}",
                        "-define", f"dds:mipmaps={mips - 1}", dds], check=True)
        data = open(dds, "rb").read()
    assert data[:4] == b"DDS ", "not a DDS"
    dds_mips = struct.unpack_from("<I", data, 28)[0] or 1
    body = data[128:]
    levels, off, lw, lh = [], 0, w, h
    for _ in range(min(mips, dds_mips)):
        size = max(1, (lw + 3) // 4) * max(1, (lh + 3) // 4) * block
        levels.append(body[off:off + size])
        off += size
        lw, lh = max(1, lw // 2), max(1, lh // 2)
    header_size = 4 + 4 + 4 + 8 + 64 + 64 + 1024
    offsets, sizes, pos = [], [], header_size
    for lv in levels:
        offsets.append(pos); sizes.append(len(lv)); pos += len(lv)
    offsets += [0] * (16 - len(offsets)); sizes += [0] * (16 - len(sizes))
    out = bytearray(b"BLP2")
    out += struct.pack("<I", 1)                               # type: DirectX
    out += struct.pack("<BBBB", 2, 0 if opaque else 8, 0 if opaque else 7, 1 if len(levels) > 1 else 0)
    out += struct.pack("<II", w, h)
    out += struct.pack("<16I", *offsets) + struct.pack("<16I", *sizes)
    out += b"\0" * 1024                                       # unused palette
    for lv in levels:
        out += lv
    open(dst, "wb").write(out)
    return fmt, len(levels)


if __name__ == "__main__":
    root = sys.argv[1]
    for d, _, files in os.walk(root):
        for f in sorted(files):
            if not f.endswith(".tga"):
                continue
            src = os.path.join(d, f)
            dst = src[:-4] + ".blp"
            fmt, n = to_blp(src, dst)
            back = Image.open(dst).convert("RGBA")             # read-back check
            assert back.size == Image.open(src).size
            print(f"{dst}  {fmt}  {n} mips  {os.path.getsize(src)//1024} KB -> {os.path.getsize(dst)//1024} KB")
