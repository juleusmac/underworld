"""Generate crisp 512px-1024px textures for Quality Sample Revision 2:
- Character streetwear PBR textures (washed denim jacket, heather hoodie, dark jeans, sneakers, warm skin)
- Vehicle details (California license plate '1929 OAK', honeycomb grille)
- Street storytelling (Oakland street sign 'ADELINE ST / 8TH ST', barbershop sidewalk chalkboard, vintage wall poster)
- Sharpened 1024px/512px shared PBR copies for VRAM consolidation (no duplicate 2K GLB embeds)
"""
import math
import os
import random
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
TEX_DIR = os.path.join(ROOT, "assets", "textures", "quality_sample")
os.makedirs(TEX_DIR, exist_ok=True)


def get_font(size, bold=True):
    for p in [
        r"C:\Windows\Fonts\arialbd.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
        r"C:\Windows\Fonts\impact.ttf",
        r"C:\Windows\Fonts\calibrib.ttf",
    ]:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except Exception:
                pass
    return ImageFont.load_default()


def make_denim_texture():
    """Dark washed indigo denim jacket weave with subtle diagonal twill & seam fade."""
    w, h = 512, 512
    im = Image.new("RGB", (w, h), (34, 46, 66))
    px = im.load()
    rng = random.Random(101)
    for y in range(h):
        for x in range(w):
            twill = ((x + y) % 4 == 0)
            n = rng.randint(-6, 6)
            base_r = 32 + (7 if twill else 0) + n
            base_g = 44 + (9 if twill else 0) + n
            base_b = 64 + (12 if twill else 0) + n
            # Subtle vertical washed fade
            fade = 1.0 + 0.10 * math.sin(x * 0.04) * math.cos(y * 0.03)
            px[x, y] = (
                max(10, min(255, int(base_r * fade))),
                max(14, min(255, int(base_g * fade))),
                max(20, min(255, int(base_b * fade))),
            )
    draw = ImageDraw.Draw(im)
    # Subtle contrast gold-tan denim topstitching seams
    for sx in (64, 192, 320, 448):
        for sy in range(0, h, 10):
            draw.line([(sx, sy), (sx, sy + 5)], fill=(156, 124, 74), width=2)
    im.save(os.path.join(TEX_DIR, "qs_r2_denim.png"))


def make_hoodie_texture():
    """Heather charcoal-grey cotton fleece knit."""
    w, h = 512, 512
    im = Image.new("RGB", (w, h), (76, 78, 82))
    px = im.load()
    rng = random.Random(102)
    for y in range(h):
        for x in range(w):
            fleck = rng.randint(-12, 12)
            rib = 4 if (y % 3 == 0) else 0
            v = max(24, min(220, 78 + fleck + rib))
            px[x, y] = (v, v + 1, v + 3)
    im.save(os.path.join(TEX_DIR, "qs_r2_hoodie.png"))


def make_jeans_texture():
    """Weathered charcoal-black streetwear denim pants."""
    w, h = 512, 512
    im = Image.new("RGB", (w, h), (30, 32, 36))
    px = im.load()
    rng = random.Random(103)
    for y in range(h):
        for x in range(w):
            twill = 4 if ((x + y) % 3 == 0) else 0
            n = rng.randint(-5, 5)
            # Subtle knee/thigh wear fade
            wear = 1.0 + 0.14 * math.exp(-((y - 256) ** 2) / 14000.0)
            v = max(14, min(140, int((30 + twill + n) * wear)))
            px[x, y] = (v, v + 1, v + 4)
    im.save(os.path.join(TEX_DIR, "qs_r2_jeans.png"))


def make_license_plate():
    """Fictional Oakland CA-style plate: 1929 OAK."""
    w, h = 512, 256
    im = Image.new("RGB", (w, h), (222, 224, 220))
    draw = ImageDraw.Draw(im)
    draw.rounded_rectangle([8, 8, w - 9, h - 9], radius=16, outline=(36, 52, 92), width=6)
    f_top = get_font(34, bold=True)
    f_num = get_font(96, bold=True)
    draw.text((130, 22), "CALIFORNIA", fill=(168, 38, 34), font=f_top)
    draw.text((38, 92), "1929 OAK", fill=(28, 44, 88), font=f_num)
    im.save(os.path.join(TEX_DIR, "qs_r2_plate.png"))


def make_street_sign():
    """Authentic green Oakland street sign: ADELINE ST."""
    w, h = 512, 128
    im = Image.new("RGB", (w, h), (24, 86, 52))
    draw = ImageDraw.Draw(im)
    draw.rounded_rectangle([6, 6, w - 7, h - 7], radius=10, outline=(228, 232, 224), width=5)
    f = get_font(56, bold=True)
    tb = draw.textbbox((0, 0), "ADELINE ST", font=f)
    tx = (w - (tb[2] - tb[0])) // 2
    draw.text((tx, 30), "ADELINE ST", fill=(238, 240, 234), font=f)
    im.save(os.path.join(TEX_DIR, "qs_r2_street_sign.png"))


def make_chalkboard_menu():
    """Sidewalk A-frame chalkboard outside 1929 Cuts & Fades."""
    w, h = 256, 384
    im = Image.new("RGB", (w, h), (24, 26, 28))
    draw = ImageDraw.Draw(im)
    draw.rectangle([10, 10, w - 11, h - 11], outline=(132, 98, 62), width=10)
    draw.rectangle([24, 24, w - 25, h - 25], outline=(196, 178, 134), width=2)
    f1 = get_font(28, bold=True)
    f2 = get_font(22, bold=True)
    f3 = get_font(18, bold=False)
    draw.text((40, 46), "1929 CUTS", fill=(238, 220, 172), font=f1)
    draw.line([(36, 86), (w - 36, 86)], fill=(196, 178, 134), width=2)
    draw.text((44, 110), "FADES ...... $35", fill=(224, 224, 218), font=f2)
    draw.text((44, 154), "TAPERS ..... $30", fill=(224, 224, 218), font=f2)
    draw.text((44, 198), "BEARD TRIM . $20", fill=(224, 224, 218), font=f2)
    draw.text((44, 242), "LINE UP .... $18", fill=(224, 224, 218), font=f2)
    draw.line([(36, 294), (w - 36, 294)], fill=(168, 68, 52), width=2)
    draw.text((46, 314), "WALK-INS WELCOME", fill=(228, 184, 114), font=f3)
    im.save(os.path.join(TEX_DIR, "qs_r2_chalkboard.png"))


def make_wall_poster():
    """Weathered West Oakland neighborhood music/show flyer for environmental storytelling."""
    w, h = 256, 384
    im = Image.new("RGB", (w, h), (196, 168, 116))
    draw = ImageDraw.Draw(im)
    draw.rectangle([12, 12, w - 13, h - 13], outline=(24, 22, 20), width=6)
    draw.rectangle([22, 22, w - 23, 120], fill=(142, 34, 28))
    f1 = get_font(34, bold=True)
    f2 = get_font(24, bold=True)
    draw.text((34, 42), "OAKLAND", fill=(238, 224, 188), font=f1)
    draw.text((34, 146), "LATE NIGHT", fill=(24, 22, 20), font=f1)
    draw.text((46, 196), "LIVE JAZZ &", fill=(24, 22, 20), font=f2)
    draw.text((42, 232), "VINYL NIGHT", fill=(24, 22, 20), font=f2)
    draw.rectangle([26, 286, w - 27, 356], fill=(24, 26, 30))
    draw.text((38, 306), "7TH & ADELINE", fill=(228, 186, 108), font=f2)
    im.save(os.path.join(TEX_DIR, "qs_r2_poster.png"))


if __name__ == "__main__":
    make_denim_texture()
    make_hoodie_texture()
    make_jeans_texture()
    make_license_plate()
    make_street_sign()
    make_chalkboard_menu()
    make_wall_poster()
    print("OK: Generated 7 Revision 2 textures in", TEX_DIR)
