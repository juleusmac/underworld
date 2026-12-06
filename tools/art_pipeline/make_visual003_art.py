"""VISUAL-003 Iconic Oakland Street Art, Banners & Neon Signage Generator (Pillow).
Creates crisp, commercial-safe, original textures inspired by the owner's concept art:
- oakland_street_banner.png (256x512 navy banner with stylized oak tree emblem + OAKLAND)
- underworld_mural_wall.png (1024x512 colorful urban graffiti wall with THE UNDERWORLD + gold crown)
- sign_bar_vertical.png (128x512 glowing red vertical BAR blade sign)
- sign_oakland_neon.png (512x192 glowing warm red/amber OAKLAND storefront neon)
"""
import math
import os
from PIL import Image, ImageDraw, ImageFont

OUT_DIR = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo\assets\textures\west_oakland"
os.makedirs(OUT_DIR, exist_ok=True)


def get_font(size: int, bold: bool = True):
    candidates = [
        r"C:\Windows\Fonts\impact.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
        r"C:\Windows\Fonts\arialbd.ttf",
        r"C:\Windows\Fonts\consolab.ttf",
    ]
    for p in candidates:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except Exception:
                pass
    return ImageFont.load_default()


def make_oakland_banner():
    w, h = 256, 512
    img = Image.new("RGB", (w, h), (22, 34, 58))
    dr = ImageDraw.Draw(img)
    # Border trim
    dr.rectangle([8, 8, w - 9, h - 9], outline=(195, 205, 220), width=4)
    # Stylized white/silver Oakland Oak Tree emblem
    cx, cy = w // 2, 200
    # Canopy clusters
    for ox, oy, rx, ry in [
        (0, -45, 76, 54), (-48, -15, 48, 38), (48, -15, 48, 38),
        (-28, -68, 44, 34), (28, -68, 44, 34), (0, -82, 52, 34),
    ]:
        dr.ellipse([cx + ox - rx, cy + oy - ry, cx + ox + rx, cy + oy + ry], fill=(228, 234, 242))
    # Subtle navy leaf cutouts
    for ox, oy, r in [(-24, -42, 8), (20, -52, 9), (0, -28, 7), (-40, -18, 6), (38, -22, 7)]:
        dr.ellipse([cx + ox - r, cy + oy - r, cx + ox + r, cy + oy + r], fill=(26, 40, 68))
    # Trunk & roots
    dr.polygon([(cx - 14, cy + 10), (cx + 14, cy + 10), (cx + 22, cy + 95), (cx - 22, cy + 95)], fill=(228, 234, 242))
    dr.polygon([(cx - 48, cy + 102), (cx + 48, cy + 102), (cx + 22, cy + 88), (cx - 22, cy + 88)], fill=(228, 234, 242))
    # OAKLAND text
    f = get_font(44, True)
    bbox = dr.textbbox((0, 0), "OAKLAND", font=f)
    tw = bbox[2] - bbox[0]
    dr.text(((w - tw) // 2, 342), "OAKLAND", fill=(238, 242, 248), font=f)
    dr.rectangle([32, 408, w - 32, 414], fill=(214, 168, 64))
    out = os.path.join(OUT_DIR, "oakland_street_banner.png")
    img.save(out)
    print("BANNER_OK:", out)


def make_underworld_mural():
    w, h = 1024, 512
    img = Image.new("RGB", (w, h), (156, 134, 88))
    dr = ImageDraw.Draw(img)
    # Weathered concrete wall horizontal bands + vibrant street-art spray splashes
    for y in range(0, h, 8):
        s = int(6 * math.sin(y * 0.08))
        dr.line([(0, y), (w, y)], fill=(150 + s, 128 + s, 84 + s), width=8)
    # Colorful mural background bursts (teal, magenta, orange, royal blue, gold)
    splashes = [
        (240, 260, 190, 150, (32, 118, 168)),
        (512, 270, 260, 175, (28, 42, 86)),
        (770, 250, 185, 145, (186, 56, 82)),
        (360, 320, 140, 95, (218, 128, 34)),
        (670, 310, 145, 100, (124, 52, 148)),
        (512, 250, 210, 130, (22, 30, 52)),
    ]
    for cx, cy, rx, ry, col in splashes:
        dr.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=col)
    # Gold crown emblem above text
    crown_pts = [
        (450, 175), (435, 112), (482, 145), (512, 92),
        (542, 145), (589, 112), (574, 175),
    ]
    dr.polygon(crown_pts, fill=(242, 192, 48), outline=(255, 232, 132))
    # Bold street-art lettering: THE / UNDERWORLD
    f_sm = get_font(54, True)
    f_lg = get_font(112, True)
    for dx, dy, col in [(-4, 4, (14, 16, 22)), (4, 4, (14, 16, 22)), (0, 0, (242, 244, 248))]:
        b1 = dr.textbbox((0, 0), "THE", font=f_sm)
        dr.text(((w - (b1[2] - b1[0])) // 2 + dx, 182 + dy), "THE", fill=col, font=f_sm)
        b2 = dr.textbbox((0, 0), "UNDERWORLD", font=f_lg)
        dr.text(((w - (b2[2] - b2[0])) // 2 + dx, 242 + dy), "UNDERWORLD", fill=col, font=f_lg)
    out = os.path.join(OUT_DIR, "underworld_mural_wall.png")
    img.save(out)
    print("MURAL_OK:", out)


def make_vertical_bar_sign():
    w, h = 128, 512
    img = Image.new("RGB", (w, h), (18, 6, 8))
    dr = ImageDraw.Draw(img)
    dr.rectangle([8, 8, w - 9, h - 9], outline=(255, 64, 52), width=6)
    f = get_font(106, True)
    for idx, ch in enumerate("BAR"):
        bb = dr.textbbox((0, 0), ch, font=f)
        tw = bb[2] - bb[0]
        y = 32 + idx * 150
        dr.text(((w - tw) // 2 + 2, y + 2), ch, fill=(220, 30, 25), font=f)
        dr.text(((w - tw) // 2, y), ch, fill=(255, 210, 195), font=f)
    out = os.path.join(OUT_DIR, "sign_bar_vertical.png")
    img.save(out)
    print("BAR_SIGN_OK:", out)


def make_oakland_neon():
    w, h = 512, 192
    img = Image.new("RGB", (w, h), (12, 6, 8))
    dr = ImageDraw.Draw(img)
    dr.rectangle([6, 6, w - 7, h - 7], outline=(255, 88, 54), width=4)
    f = get_font(96, True)
    bb = dr.textbbox((0, 0), "OAKLAND", font=f)
    tw, th = bb[2] - bb[0], bb[3] - bb[1]
    dr.text(((w - tw) // 2 + 3, (h - th) // 2 - 8), "OAKLAND", fill=(235, 42, 32), font=f)
    dr.text(((w - tw) // 2, (h - th) // 2 - 10), "OAKLAND", fill=(255, 224, 200), font=f)
    out = os.path.join(OUT_DIR, "sign_oakland_neon.png")
    img.save(out)
    print("OAKLAND_NEON_OK:", out)


if __name__ == "__main__":
    make_oakland_banner()
    make_underworld_mural()
    make_vertical_bar_sign()
    make_oakland_neon()
