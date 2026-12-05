"""Generates 512x512 PBR clothing textures for THE UNDERWORLD Main Character
matching the owner's turnaround reference (black velvet with gold baroque damask
embroidery on lower hem/cuffs/back, burgundy & gold patterned shirt).
"""
import math
import os
from PIL import Image, ImageDraw

OUT_DIR = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo\assets\textures\west_oakland"
os.makedirs(OUT_DIR, exist_ok=True)


def make_velvet_gold_jacket():
    w, h = 512, 512
    img = Image.new("RGB", (w, h), (16, 15, 18))
    dr = ImageDraw.Draw(img)
    gold_hi = (212, 174, 88)
    gold_mid = (168, 130, 58)
    gold_lo = (118, 88, 36)

    # Subtle velvet weave sheen
    for y in range(0, h, 4):
        shade = 15 + int(3 * math.sin(y * 0.25))
        dr.line([(0, y), (w, y)], fill=(shade, shade, shade + 2))

    # Ornate gold baroque filigree medallions along the lower third & repeating cuff/back motifs
    def draw_baroque_motif(cx, cy, r):
        for k in range(8):
            ang = (k / 8.0) * math.tau
            px = cx + math.cos(ang) * r
            py = cy + math.sin(ang) * r
            dr.ellipse([px - r * 0.28, py - r * 0.28, px + r * 0.28, py + r * 0.28], outline=gold_mid, width=2)
            px2 = cx + math.cos(ang + 0.39) * r * 0.65
            py2 = cy + math.sin(ang + 0.39) * r * 0.65
            dr.ellipse([px2 - r * 0.16, py2 - r * 0.16, px2 + r * 0.16, py2 + r * 0.16], fill=gold_lo, outline=gold_hi)
        dr.ellipse([cx - r * 0.35, cy - r * 0.35, cx + r * 0.35, cy + r * 0.35], outline=gold_hi, width=3)
        dr.ellipse([cx - r * 0.14, cy - r * 0.14, cx + r * 0.14, cy + r * 0.14], fill=gold_hi)

    for row_y, rad in [(395, 42), (240, 30)]:
        for x in range(64, w, 128):
            draw_baroque_motif(x, row_y, rad)

    # Gold piping border near hem/cuff
    dr.rectangle([0, 470, w, 476], fill=gold_hi)
    dr.rectangle([0, 480, w, 483], fill=gold_mid)

    out = os.path.join(OUT_DIR, "main_char_velvet_gold_albedo.png")
    img.save(out)
    print("JACKET_TEX_OK:", out)


def make_burgundy_gold_shirt():
    w, h = 512, 512
    img = Image.new("RGB", (w, h), (104, 22, 32))
    dr = ImageDraw.Draw(img)
    gold = (210, 172, 82)
    dark = (68, 12, 20)
    for x in range(0, w, 64):
        dr.rectangle([x + 28, 0, x + 36, h], fill=dark)
        dr.line([(x + 26, 0), (x + 26, h)], fill=gold, width=2)
        dr.line([(x + 38, 0), (x + 38, h)], fill=gold, width=2)
        for y in range(16, h, 48):
            dr.ellipse([x + 22, y - 10, x + 42, y + 10], outline=gold, width=2)
            dr.ellipse([x + 28, y - 4, x + 36, y + 4], fill=gold)
    out = os.path.join(OUT_DIR, "main_char_shirt_albedo.png")
    img.save(out)
    print("SHIRT_TEX_OK:", out)


if __name__ == "__main__":
    make_velvet_gold_jacket()
    make_burgundy_gold_shirt()
