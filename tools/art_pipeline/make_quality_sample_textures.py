"""Generate premium weathered urban textures for the West Oakland Visual-Quality Sample.
Avoids flat MS-Paint blocks: uses deep shadow gradients, ambient occlusion, weathering,
and realistic dark-contrast interior depth cards designed to sit BEHIND reflective glass.
"""
import math
import os
import random
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo"
TEX_DIR = os.path.join(ROOT, "assets", "textures", "quality_sample")
os.makedirs(TEX_DIR, exist_ok=True)


def get_font(size, bold=True):
    candidates = [
        r"C:\Windows\Fonts\arialbd.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
        r"C:\Windows\Fonts\georgiab.ttf",
        r"C:\Windows\Fonts\impact.ttf",
        r"C:\Windows\Fonts\calibrib.ttf",
    ]
    for p in candidates:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except Exception:
                pass
    return ImageFont.load_default()


def add_weathering(im, noise_strength=10, vertical_streaks=True, vignette=0.22, seed=1929):
    rng = random.Random(seed)
    w, h = im.size
    px = im.load()
    streak = [rng.uniform(-1.0, 1.0) for _ in range(w)]
    for x in range(1, w - 1):
        streak[x] = (streak[x - 1] + streak[x] + streak[x + 1]) / 3.0

    for y in range(h):
        vy = (y / float(max(1, h - 1)))
        # Top/bottom subtle AO + rain grime at bottom
        tb = 1.0 - vignette * (2.0 * abs(vy - 0.5)) ** 2
        if vy > 0.82:
            tb *= (1.0 - (vy - 0.82) * 1.15)
        for x in range(w):
            vx = (x / float(max(1, w - 1)))
            lr = 1.0 - (vignette * 0.65) * (2.0 * abs(vx - 0.5)) ** 2
            r, g, b = px[x, y][:3]
            n = rng.randint(-noise_strength, noise_strength)
            st = int(streak[x] * 12 * (1.0 - vy * 0.4)) if vertical_streaks else 0
            f = tb * lr
            nr = max(0, min(255, int((r + n + st) * f)))
            ng = max(0, min(255, int((g + n + st) * f)))
            nb = max(0, min(255, int((b + n + st) * f)))
            px[x, y] = (nr, ng, nb)


def make_hq_sign(filename, bg_top, bg_bot, border_col, title, sub, title_col, sub_col, accent_col):
    w, h = 1024, 256
    im = Image.new("RGB", (w, h), bg_top)
    draw = ImageDraw.Draw(im)
    # Subtle vertical gradient
    for y in range(h):
        t = y / float(h - 1)
        c = tuple(int(bg_top[i] * (1.0 - t) + bg_bot[i] * t) for i in range(3))
        draw.line([(0, y), (w, y)], fill=c)

    # Recessed outer metallic bezel & inner pinstripe border
    draw.rectangle([4, 4, w - 5, h - 5], outline=(24, 24, 26), width=8)
    draw.rectangle([16, 16, w - 17, h - 17], outline=border_col, width=4)
    draw.rectangle([26, 26, w - 27, h - 27], outline=accent_col, width=2)

    # Corner rivets
    for rx in (38, w - 38):
        for ry in (38, h - 38):
            draw.ellipse([rx - 5, ry - 5, rx + 5, ry + 5], fill=(40, 42, 46), outline=border_col)

    f_title = get_font(68, bold=True)
    f_sub = get_font(28, bold=True)
    tb = draw.textbbox((0, 0), title, font=f_title)
    tw = tb[2] - tb[0]
    tx = (w - tw) // 2
    # Subtle drop shadow
    draw.text((tx + 4, 52), title, fill=(10, 10, 12), font=f_title)
    draw.text((tx, 48), title, fill=title_col, font=f_title)

    # Divider rule
    draw.line([(120, 144), (w - 120, 144)], fill=accent_col, width=2)

    sb = draw.textbbox((0, 0), sub, font=f_sub)
    sw = sb[2] - sb[0]
    sx = (w - sw) // 2
    draw.text((sx + 2, 166), sub, fill=(10, 10, 12), font=f_sub)
    draw.text((sx, 164), sub, fill=sub_col, font=f_sub)

    add_weathering(im, noise_strength=7, vertical_streaks=True, vignette=0.26, seed=hash(filename) & 0xFFFF)
    im.save(os.path.join(TEX_DIR, filename))


def make_window_barber_interior():
    w, h = 512, 512
    im = Image.new("RGB", (w, h), (18, 16, 15))
    draw = ImageDraw.Draw(im)
    # Dark ceiling -> warm ochre-lit back wall -> dark wood wainscoting
    for y in range(h):
        t = y / float(h)
        if t < 0.24:
            # Dark shadowed ceiling
            k = t / 0.24
            c = (int(18 + 26 * k), int(16 + 22 * k), int(15 + 18 * k))
        elif t < 0.68:
            # Warm interior wall lit by pendant lamps
            c = (78, 62, 46)
        else:
            # Dark espresso wood wainscoting
            c = (34, 24, 18)
        draw.line([(0, y), (w, y)], fill=c)

    # Soft overhead warm pendant lamp pools
    glow = Image.new("RGB", (w, h), (0, 0, 0))
    gdraw = ImageDraw.Draw(glow)
    for lx in (130, 382):
        gdraw.ellipse([lx - 90, 60, lx + 90, 290], fill=(115, 82, 42))
        gdraw.ellipse([lx - 26, 98, lx + 26, 126], fill=(235, 195, 125))
    glow = glow.filter(ImageFilter.GaussianBlur(24))
    # Additive blend
    px1, px2 = im.load(), glow.load()
    for y in range(h):
        for x in range(w):
            r1, g1, b1 = px1[x, y]
            r2, g2, b2 = px2[x, y]
            px1[x, y] = (min(255, r1 + r2), min(255, g1 + g2), min(255, b1 + b2))

    draw = ImageDraw.Draw(im)
    # Two framed wall mirrors + counter shelf
    for mx in (70, 290):
        draw.rectangle([mx, 145, mx + 150, 315], fill=(46, 52, 58), outline=(28, 20, 14), width=8)
        draw.line([(mx + 14, 160), (mx + 56, 295)], fill=(96, 104, 112), width=3)
    draw.rectangle([0, 338, w, 362], fill=(42, 30, 22))
    # Barber chair silhouettes in foreground shadow
    for cx in (145, 365):
        draw.rounded_rectangle([cx - 34, 290, cx + 34, 385], radius=12, fill=(22, 18, 18))
        draw.rectangle([cx - 12, 385, cx + 12, 465], fill=(48, 50, 54))
    # Subtle hanging Venetian blind slats at very top
    for by in range(0, 72, 10):
        draw.rectangle([0, by, w, by + 6], fill=(28, 24, 20))
    add_weathering(im, noise_strength=6, vertical_streaks=False, vignette=0.45, seed=301)
    im.save(os.path.join(TEX_DIR, "qs_window_barber_interior.png"))


def make_window_market_interior():
    w, h = 512, 512
    im = Image.new("RGB", (w, h), (22, 24, 22))
    draw = ImageDraw.Draw(im)
    # Deep recessed ceiling & dim interior store depth
    for y in range(h):
        t = y / float(h)
        if t < 0.22:
            c = (24, 26, 26)
        elif t < 0.72:
            c = (56, 54, 48)
        else:
            c = (26, 26, 28)
        draw.line([(0, y), (w, y)], fill=c)

    # Warm fluorescent strips on ceiling (dimmed so never blown out)
    for lx in (90, 300):
        draw.rectangle([lx, 42, lx + 120, 54], fill=(210, 198, 165))

    # Distant backlit drink cooler silhouettes on back wall
    for cx in (44, 190, 336):
        draw.rectangle([cx, 130, cx + 128, 355], fill=(115, 132, 140), outline=(28, 30, 34), width=6)
        for sy in range(165, 345, 38):
            draw.rectangle([cx + 6, sy, cx + 122, sy + 6], fill=(32, 34, 38))
            for bx in range(cx + 12, cx + 116, 14):
                col = random.Random(bx * 31 + sy).choice([(128, 42, 38), (44, 96, 58), (42, 74, 120), (156, 118, 42)])
                draw.rectangle([bx, sy - 22, bx + 9, sy - 1], fill=col)

    # Foreground dark shelf silhouette + subtle glowing red/amber OPEN sign
    draw.rectangle([0, 358, w, h], fill=(20, 20, 22))
    draw.rounded_rectangle([32, 162, 136, 212], radius=8, fill=(24, 12, 12), outline=(195, 58, 44), width=3)
    f_open = get_font(28, bold=True)
    draw.text((48, 171), "OPEN", fill=(235, 92, 66), font=f_open)

    im = im.filter(ImageFilter.GaussianBlur(1.2))
    add_weathering(im, noise_strength=6, vertical_streaks=False, vignette=0.48, seed=302)
    im.save(os.path.join(TEX_DIR, "qs_window_market_interior.png"))


def make_window_residential_curtain():
    w, h = 512, 512
    im = Image.new("RGB", (w, h), (20, 22, 26))
    draw = ImageDraw.Draw(im)
    # Soft warm interior lamp glow low in the room, cool dark shadow above
    for y in range(h):
        t = y / float(h)
        glow = math.exp(-((t - 0.66) ** 2) / 0.14)
        r = int(20 + 112 * glow)
        g = int(22 + 82 * glow)
        b = int(28 + 46 * glow)
        draw.line([(0, y), (w, y)], fill=(r, g, b))

    # Venetian blinds on upper 55% with soft gaps
    for by in range(8, 280, 16):
        draw.rectangle([0, by, w, by + 10], fill=(38, 36, 34))
        draw.line([(0, by + 10), (w, by + 10)], fill=(18, 18, 20), width=2)

    # Draped curtains on left & right edges
    for x in range(0, 96):
        fold = int(12 * math.sin(x * 0.22))
        c = (max(10, 48 + fold), max(10, 44 + fold), max(10, 40 + fold))
        draw.line([(x, 0), (x, h)], fill=c)
    for x in range(w - 96, w):
        fold = int(12 * math.sin(x * 0.22))
        c = (max(10, 48 + fold), max(10, 44 + fold), max(10, 40 + fold))
        draw.line([(x, 0), (x, h)], fill=c)

    add_weathering(im, noise_strength=5, vertical_streaks=False, vignette=0.42, seed=303)
    im.save(os.path.join(TEX_DIR, "qs_window_residential_curtain.png"))


def make_cooler_doors_hq():
    w, h = 512, 512
    im = Image.new("RGB", (w, h), (26, 28, 32))
    draw = ImageDraw.Draw(im)
    rng = random.Random(404)
    # 3 commercial glass doors with heavy dark frames, interior shadow gradients, muted realistic drinks
    door_w = 152
    for d in range(3):
        x0 = 16 + d * 164
        x1 = x0 + door_w
        # Outer metallic frame
        draw.rectangle([x0, 14, x1, h - 16], fill=(34, 38, 42), outline=(18, 20, 22), width=4)
        # Inner backlit cooler interior (soft cool-white glow, deeper shadow at bottom)
        for y in range(28, h - 30):
            t = (y - 28) / float(h - 58)
            lum = int(168 - 55 * t)
            draw.line([(x0 + 10, y), (x1 - 10, y)], fill=(int(lum * 0.90), int(lum * 0.95), min(255, int(lum * 1.02))))

        # 5 metal wire shelves with realistic cast shadow below each shelf
        palette = [
            (138, 38, 34),  # cola red
            (42, 92, 56),   # ginger/lime green
            (38, 72, 118),  # water blue
            (168, 122, 42), # amber tea/beer
            (156, 152, 144),# silver can
            (92, 48, 34),   # root beer
        ]
        for s in range(5):
            sy = 98 + s * 78
            # Bottles/cans on shelf
            col = palette[(d * 2 + s) % len(palette)]
            bx = x0 + 16
            while bx < x1 - 22:
                bw = rng.randint(11, 15)
                bh = rng.randint(36, 48)
                # Subtle cylindrical shading
                draw.rectangle([bx, sy - bh, bx + bw, sy - 2], fill=col)
                draw.rectangle([bx + 2, sy - bh + 2, bx + 4, sy - 4], fill=(min(255, col[0] + 45), min(255, col[1] + 45), min(255, col[2] + 45)))
                # Label band
                draw.rectangle([bx, sy - int(bh * 0.65), bx + bw, sy - int(bh * 0.35)], fill=(210, 204, 192))
                # Cap
                draw.rectangle([bx + 3, sy - bh - 5, bx + bw - 3, sy - bh], fill=(28, 28, 30))
                bx += bw + 4
            # Metal shelf front rail + under-shelf shadow
            draw.rectangle([x0 + 10, sy - 2, x1 - 10, sy + 5], fill=(38, 40, 44))
            draw.rectangle([x0 + 10, sy + 5, x1 - 10, sy + 14], fill=(72, 78, 86))

        # Diagonal glass reflection sheen + vertical chrome handle
        draw.polygon([(x0 + 14, 32), (x0 + 52, 32), (x0 + 14, 175)], fill=(182, 192, 202))
        draw.rectangle([x1 - 18, 195, x1 - 11, 315], fill=(175, 180, 188), outline=(22, 24, 26), width=1)

    add_weathering(im, noise_strength=4, vertical_streaks=False, vignette=0.14, seed=405)
    im.save(os.path.join(TEX_DIR, "qs_cooler_doors_hq.png"))


def make_market_shelves_hq():
    w, h = 512, 512
    im = Image.new("RGB", (w, h), (22, 20, 18))
    draw = ImageDraw.Draw(im)
    rng = random.Random(505)
    # 4 well-proportioned grocery shelves with deep AO under each shelf lip
    palette = [
        (132, 46, 38), (156, 118, 48), (48, 84, 62), (46, 68, 102),
        (146, 138, 122), (108, 56, 44), (82, 54, 88), (126, 82, 42)
    ]
    for row in range(4):
        sy = 114 + row * 124
        # Dark recessed gondola back panel
        draw.rectangle([0, sy - 108, w, sy - 8], fill=(26, 24, 22))
        x = 10
        while x < w - 18:
            bw = rng.randint(24, 48)
            bh = rng.randint(52, 86)
            col = rng.choice(palette)
            # Box body + shaded side edge
            x2 = min(w - 8, x + bw)
            draw.rectangle([x, sy - 8 - bh, x2, sy - 8], fill=col)
            if x2 - x > 8:
                draw.rectangle([x + 3, sy - 8 - bh + 8, x2 - 3, sy - 8 - bh + 26], fill=(214, 206, 188))
                draw.rectangle([x2 - 5, sy - 8 - bh, x2, sy - 8], fill=(max(0, col[0] - 30), max(0, col[1] - 30), max(0, col[2] - 30)))
            x += bw + rng.randint(4, 10)
        # Cream-beige steel shelf lip + price tag strip + deep cast shadow below
        draw.rectangle([0, sy - 8, w, sy + 4], fill=(168, 160, 146))
        draw.rectangle([0, sy - 4, w, sy + 1], fill=(208, 198, 164))
        draw.rectangle([0, sy + 4, w, sy + 16], fill=(14, 12, 12))

    add_weathering(im, noise_strength=6, vertical_streaks=False, vignette=0.18, seed=506)
    im.save(os.path.join(TEX_DIR, "qs_market_shelves_hq.png"))


def make_bulkhead_tile():
    w, h = 512, 512
    im = Image.new("RGB", (w, h), (34, 44, 42))
    draw = ImageDraw.Draw(im)
    rng = random.Random(606)
    tw, th = 64, 32
    for row in range(h // th):
        offset = (tw // 2) if (row % 2 == 1) else 0
        for col in range(-1, (w // tw) + 2):
            x0 = col * tw + offset
            y0 = row * th
            v = rng.randint(-7, 7)
            c = (max(12, 34 + v), max(16, 48 + v), max(16, 45 + v))
            draw.rectangle([x0 + 2, y0 + 2, x0 + tw - 2, y0 + th - 2], fill=c)
    add_weathering(im, noise_strength=5, vertical_streaks=True, vignette=0.20, seed=607)
    im.save(os.path.join(TEX_DIR, "qs_bulkhead_tile.png"))


if __name__ == "__main__":
    make_hq_sign(
        "qs_sign_barber_hq.png",
        bg_top=(28, 22, 20), bg_bot=(16, 12, 12),
        border_col=(188, 152, 92), accent_col=(138, 52, 42),
        title="1929 CUTS & FADES",
        sub="WEST OAKLAND BARBERSHOP  ·  WALK-INS WELCOME",
        title_col=(236, 214, 164), sub_col=(204, 186, 152),
    )
    make_hq_sign(
        "qs_sign_market_hq.png",
        bg_top=(22, 48, 36), bg_bot=(14, 32, 24),
        border_col=(208, 178, 102), accent_col=(148, 122, 68),
        title="ADELINE CORNER MARKET",
        sub="GROCERIES  ·  FRESH DELI  ·  COLD DRINKS",
        title_col=(238, 228, 192), sub_col=(196, 210, 184),
    )
    make_window_barber_interior()
    make_window_market_interior()
    make_window_residential_curtain()
    make_cooler_doors_hq()
    make_market_shelves_hq()
    make_bulkhead_tile()
    print("OK: Generated 8 quality-sample textures in", TEX_DIR)
