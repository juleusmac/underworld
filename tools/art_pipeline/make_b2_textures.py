"""Generate crisp 512px fictional Oakland signage & stocked market interior textures for Milestone B-2."""
import os
import random
from PIL import Image, ImageDraw, ImageFont

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
TEX_DIR = os.path.join(ROOT, "assets", "textures", "west_oakland")
os.makedirs(TEX_DIR, exist_ok=True)


def get_font(size):
    for p in [
        r"C:\Windows\Fonts\arialbd.ttf",
        r"C:\Windows\Fonts\impact.ttf",
        r"C:\Windows\Fonts\calibrib.ttf",
    ]:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except Exception:
                pass
    return ImageFont.load_default()


def add_grime(im, strength=14):
    px = im.load()
    w, h = im.size
    rng = random.Random(1929)
    for y in range(0, h, 2):
        for x in range(0, w, 2):
            r, g, b = px[x, y]
            n = rng.randint(-strength, strength)
            # subtle top/bottom weathering
            edge = 0.86 if (y < 14 or y > h - 14) else 1.0
            nr = max(0, min(255, int((r + n) * edge)))
            ng = max(0, min(255, int((g + n) * edge)))
            nb = max(0, min(255, int((b + n) * edge)))
            px[x, y] = (nr, ng, nb)
            if x + 1 < w:
                px[x + 1, y] = (nr, ng, nb)
            if y + 1 < h:
                px[x, y + 1] = (nr, ng, nb)


def make_sign(filename, bg, border, title, sub, title_col, sub_col):
    im = Image.new("RGB", (512, 128), bg)
    d = ImageDraw.Draw(im)
    d.rectangle([4, 4, 507, 123], outline=border, width=5)
    d.rectangle([12, 12, 499, 115], outline=border, width=2)
    f1 = get_font(34)
    f2 = get_font(18)
    d.text((256, 48), title, fill=title_col, font=f1, anchor="mm")
    d.text((256, 92), sub, fill=sub_col, font=f2, anchor="mm")
    add_grime(im, 10)
    out = os.path.join(TEX_DIR, filename)
    im.save(out)
    print("TEX_OK:", out)


def make_stocked_shelves():
    im = Image.new("RGB", (512, 512), (42, 44, 48))
    d = ImageDraw.Draw(im)
    rng = random.Random(42)
    palette = [
        (195, 58, 42), (225, 168, 48), (48, 122, 178), (64, 148, 86),
        (218, 212, 198), (156, 68, 138), (214, 108, 42), (44, 72, 118),
    ]
    # 5 dense grocery shelves with price tag strips & varied product boxes/cans
    for row in range(5):
        y0 = 10 + row * 100
        # dark back shadow
        d.rectangle([0, y0, 512, y0 + 84], fill=(24, 26, 30))
        x = 8
        while x < 500:
            pw = rng.randint(18, 44)
            ph = rng.randint(42, 74)
            col = rng.choice(palette)
            y_top = y0 + 84 - ph
            d.rectangle([x, y_top, min(506, x + pw), y0 + 84], fill=col, outline=(28, 28, 30), width=1)
            # product label band
            d.rectangle([x + 3, y_top + 10, min(504, x + pw - 3), y_top + 24], fill=(238, 232, 216))
            x += pw + rng.randint(2, 6)
        # steel shelf lip + yellow/white price stickers
        d.rectangle([0, y0 + 84, 512, y0 + 96], fill=(165, 168, 174))
        for px in range(14, 490, 52):
            d.rectangle([px, y0 + 86, px + 26, y0 + 94], fill=(242, 224, 120))
    add_grime(im, 8)
    out = os.path.join(TEX_DIR, "market_shelves_stocked_b2.png")
    im.save(out)
    print("TEX_OK:", out)


def make_beverage_cooler():
    im = Image.new("RGB", (512, 512), (210, 228, 238))
    d = ImageDraw.Draw(im)
    rng = random.Random(99)
    bottle_cols = [(185, 36, 36), (36, 132, 72), (38, 96, 185), (225, 152, 34), (165, 92, 42), (220, 226, 232)]
    for row in range(6):
        y0 = 12 + row * 82
        d.rectangle([12, y0, 500, y0 + 70], fill=(195, 220, 235))
        for x in range(18, 488, 24):
            c = rng.choice(bottle_cols)
            d.rectangle([x, y0 + 18, x + 18, y0 + 68], fill=c, outline=(40, 46, 52), width=1)
            d.rectangle([x + 5, y0 + 10, x + 13, y0 + 18], fill=(235, 238, 242))
        d.rectangle([10, y0 + 68, 502, y0 + 76], fill=(92, 102, 114))
    # Cooler glass door vertical mullion & handle
    d.rectangle([0, 0, 511, 511], outline=(52, 58, 66), width=12)
    d.rectangle([476, 190, 490, 320], fill=(190, 198, 206))
    out = os.path.join(TEX_DIR, "market_cooler_drinks_b2.png")
    im.save(out)
    print("TEX_OK:", out)


def main():
    make_sign("sign_adeline_corner_market_b2.png", (22, 46, 34), (218, 174, 72), "ADELINE CORNER MARKET", "GROCERIES  ·  DELI  ·  COLD DRINKS", (248, 212, 112), (234, 232, 224))
    make_sign("sign_1929_cuts_barber_b2.png", (38, 18, 22), (214, 172, 86), "1929 CUTS & FADES", "BARBERSHOP  ·  WALK-INS WELCOME", (246, 222, 168), (224, 192, 148))
    make_sign("sign_west_oakland_wash_b2.png", (20, 44, 68), (118, 202, 232), "ADELINE COIN WASH", "LAUNDROMAT  ·  OPEN 6AM - 11PM", (236, 244, 250), (154, 218, 242))
    make_stocked_shelves()
    make_beverage_cooler()


if __name__ == "__main__":
    main()
