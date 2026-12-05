import os
import math
import random
import struct
import zlib

OUT_DIR = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo\assets\textures\west_oakland"
os.makedirs(OUT_DIR, exist_ok=True)


def write_png(path: str, width: int, height: int, rgb_bytes: bytearray):
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw = bytearray()
    stride = width * 3
    for y in range(height):
        raw.append(0)
        raw.extend(rgb_bytes[y * stride : (y + 1) * stride])
    ihdr = struct.pack("!IIBBBBB", width, height, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def clamp_u8(v: float) -> int:
    return max(0, min(255, int(round(v))))


def gen_puddle_roughness(filename: str, seed: int, size: int = 256, wet_bias: float = 0.45):
    """Generates patchy after-rain puddle roughness map (dark=glossy puddle, bright=damp matte)."""
    rng = random.Random(seed)
    blobs = [(rng.uniform(0, size), rng.uniform(0, size), rng.uniform(22, 62)) for _ in range(18)]
    out = bytearray(size * size * 3)
    for y in range(size):
        for x in range(size):
            puddle = 0.0
            for bx, by, br in blobs:
                dx = min(abs(x - bx), size - abs(x - bx))
                dy = min(abs(y - by), size - abs(y - by))
                d = math.sqrt(dx * dx + dy * dy) / br
                if d < 1.0:
                    puddle = max(puddle, (1.0 - d * d) ** 1.5)
            # Low value = mirror-like wet puddle (roughness ~0.06), higher = damp asphalt/concrete (~0.62)
            noise = rng.uniform(-0.04, 0.04)
            r = max(0.05, min(0.78, (0.68 - puddle * (0.62 + wet_bias * 0.15)) + noise))
            c = clamp_u8(r * 255.0)
            idx = (y * size + x) * 3
            out[idx] = c; out[idx + 1] = c; out[idx + 2] = c
    write_png(os.path.join(OUT_DIR, filename), size, size, out)


# Clean 5x7 bitmap font for crisp illuminated storefront signage (zero external dependencies)
FONT_5X7 = {
    'A': ["01110","10001","10001","11111","10001","10001","10001"],
    'B': ["11110","10001","10001","11110","10001","10001","11110"],
    'C': ["01111","10000","10000","10000","10000","10000","01111"],
    'D': ["11110","10001","10001","10001","10001","10001","11110"],
    'E': ["11111","10000","10000","11110","10000","10000","11111"],
    'F': ["11111","10000","10000","11110","10000","10000","10000"],
    'G': ["01111","10000","10000","10111","10001","10001","01110"],
    'H': ["10001","10001","10001","11111","10001","10001","10001"],
    'I': ["11111","00100","00100","00100","00100","00100","11111"],
    'K': ["10001","10010","10100","11000","10100","10010","10001"],
    'L': ["10000","10000","10000","10000","10000","10000","11111"],
    'M': ["10001","11011","10101","10101","10001","10001","10001"],
    'N': ["10001","11001","10101","10011","10001","10001","10001"],
    'O': ["01110","10001","10001","10001","10001","10001","01110"],
    'P': ["11110","10001","10001","11110","10000","10000","10000"],
    'R': ["11110","10001","10001","11110","10100","10010","10001"],
    'S': ["01111","10000","10000","01110","00001","00001","11110"],
    'T': ["11111","00100","00100","00100","00100","00100","00100"],
    'U': ["10001","10001","10001","10001","10001","10001","01110"],
    'W': ["10001","10001","10001","10101","10101","11011","10001"],
    '1': ["00100","01100","00100","00100","00100","00100","01110"],
    '2': ["01110","10001","00001","00110","01000","10000","11111"],
    '9': ["01110","10001","10001","01111","00001","00001","01110"],
    ' ': ["00000","00000","00000","00000","00000","00000","00000"],
}


def gen_storefront_sign(filename: str, text: str, fg_rgb, glow_rgb, w: int = 512, h: int = 128):
    buf = bytearray(w * h * 3)
    # Matte dark charcoal sign backing with subtle border
    for y in range(h):
        for x in range(w):
            is_border = (x < 6 or x >= w - 6 or y < 6 or y >= h - 6)
            idx = (y * w + x) * 3
            if is_border:
                buf[idx] = clamp_u8(glow_rgb[0] * 0.45)
                buf[idx + 1] = clamp_u8(glow_rgb[1] * 0.45)
                buf[idx + 2] = clamp_u8(glow_rgb[2] * 0.45)
            else:
                buf[idx] = 16; buf[idx + 1] = 18; buf[idx + 2] = 22

    # Compute text scaling & centering
    scale = 7
    char_w = 6 * scale
    total_w = len(text) * char_w - scale
    start_x = (w - total_w) // 2
    start_y = (h - 7 * scale) // 2

    # Soft neon halo pass + crisp letter pass
    lit = [[0.0] * w for _ in range(h)]
    for ci, ch in enumerate(text.upper()):
        glyph = FONT_5X7.get(ch, FONT_5X7[' '])
        gx0 = start_x + ci * char_w
        for r in range(7):
            for c in range(5):
                if glyph[r][c] == '1':
                    for dy in range(scale):
                        for dx in range(scale):
                            px = gx0 + c * scale + dx
                            py = start_y + r * scale + dy
                            if 0 <= px < w and 0 <= py < h:
                                lit[py][px] = 1.0

    # 4px soft glow around lit pixels
    for y in range(h):
        for x in range(w):
            idx = (y * w + x) * 3
            if lit[y][x] > 0.5:
                buf[idx] = clamp_u8(fg_rgb[0])
                buf[idx + 1] = clamp_u8(fg_rgb[1])
                buf[idx + 2] = clamp_u8(fg_rgb[2])
            else:
                # Cheap local halo sample
                halo = 0.0
                for oy in (-4, -2, 0, 2, 4):
                    py = y + oy
                    if 0 <= py < h:
                        for ox in (-4, -2, 0, 2, 4):
                            px = x + ox
                            if 0 <= px < w and lit[py][px] > 0.5:
                                halo += 0.06
                if halo > 0.0:
                    halo = min(0.65, halo)
                    buf[idx] = clamp_u8(buf[idx] + glow_rgb[0] * halo)
                    buf[idx + 1] = clamp_u8(buf[idx + 1] + glow_rgb[1] * halo)
                    buf[idx + 2] = clamp_u8(buf[idx + 2] + glow_rgb[2] * halo)

    write_png(os.path.join(OUT_DIR, filename), w, h, buf)


if __name__ == "__main__":
    gen_puddle_roughness("west_asphalt_roughness.png", 3101, 256, 0.55)
    gen_puddle_roughness("west_sidewalk_roughness.png", 3102, 256, 0.48)
    gen_storefront_sign("sign_adeline_market.png", "ADELINE MARKET", (255, 215, 95), (255, 165, 35))
    gen_storefront_sign("sign_acorn_cafe.png", "ACORN CAFE", (165, 245, 255), (45, 210, 255))
    print("CINEMATIC_TEXTURES_OK")
