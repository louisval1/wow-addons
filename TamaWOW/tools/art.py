# Packs the Codex source art in art-source/ into the addon's textures in
# Media/ (power-of-two TGAs). Run tools/blp.py Media afterwards.
#   python3 tools/art.py
import os
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "art-source")
OUT = os.path.join(HERE, "..", "Media")

PETS = {"baby": "pet_baby", "child": "pet_child", "teen": "pet_teen", "oracle": "pet_adult_oracle",
        "warrior": "pet_adult_warrior", "chubby": "pet_adult_chubby", "bog": "pet_adult_bog",
        "rascal": "pet_adult_rascal"}


def load(name):
    return Image.open(os.path.join(SRC, name + ".png")).convert("RGBA")


def save(im, name):
    im.save(os.path.join(OUT, name + ".tga"))


def clean_alpha(im):
    # Colour under fully transparent pixels bleeds in when the game filters
    # the texture; make it the average edge colour instead of black/magenta.
    px = im.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                px[x, y] = (40, 90, 80, 0)
    return im


def pets():
    for key, name in PETS.items():
        src = load(name)
        sheet = Image.new("RGBA", (1024, 512), (0, 0, 0, 0))
        for i in range(8):
            col, row = i % 4, i // 4
            cell = src.crop((col * 384, row * 512, (col + 1) * 384, (row + 1) * 512))
            cell = cell.resize((192, 256), Image.LANCZOS)
            sheet.paste(cell, (col * 256 + 32, row * 256))
        save(sheet, "pet_" + key)


def device():
    src = load("device")
    im = Image.new("RGBA", (1024, 2048), (0, 0, 0, 0))
    im.paste(src, (0, 0))
    save(im, "device")
    b = load("device_button_pressed").resize((128, 128), Image.LANCZOS)
    save(b, "button_pressed")


def backgrounds():
    for key in ("shore", "reef", "lagoon", "hut"):
        src = Image.open(os.path.join(SRC, "bg_" + key + ".png")).convert("RGB").resize((1024, 768), Image.LANCZOS)
        im = Image.new("RGB", (1024, 1024), (0, 0, 0))
        im.paste(src, (0, 0))
        save(im, "bg_" + key)


def sheets():
    for name in ("icons", "items"):
        save(load(name).resize((512, 512), Image.LANCZOS), name)
    logo = load("logo").resize((1024, 341), Image.LANCZOS)
    im = Image.new("RGBA", (1024, 512), (0, 0, 0, 0))
    im.paste(logo, (0, 0))
    save(im, "logo")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    pets(); device(); backgrounds(); sheets()
    print("art packed")
