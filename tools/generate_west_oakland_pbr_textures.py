import math
import os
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


def height_to_normal(height_map, w: int, h: int, strength: float = 2.5) -> bytearray:
    out = bytearray(w * h * 3)
    for y in range(h):
        ym = (y - 1) % h
        yp = (y + 1) % h
        for x in range(w):
            xm = (x - 1) % w
            xp = (x + 1) % w
            dx = (height_map[y * w + xp] - height_map[y * w + xm]) * strength
            dy = (height_map[yp * w + x] - height_map[ym * w + x]) * strength
            nx, ny, nz = -dx, -dy, 1.0
            inv = 1.0 / math.sqrt(nx * nx + ny * ny + nz * nz)
            idx = (y * w + x) * 3
            out[idx] = clamp_u8((nx * inv * 0.5 + 0.5) * 255.0)
            out[idx + 1] = clamp_u8((ny * inv * 0.5 + 0.5) * 255.0)
            out[idx + 2] = clamp_u8((nz * inv * 0.5 + 0.5) * 255.0)
    return out


def gen_brick(size: int = 256):
    rng = random.Random(1929)
    albedo = bytearray(size * size * 3)
    hmap = [0.0] * (size * size)
    rows = 12
    cols = 6
    rh = size / rows
    cw = size / cols
    brick_tones = [[rng.uniform(-16, 16) for _ in range(cols)] for _ in range(rows)]

    for y in range(size):
        row = int(y // rh) % rows
        ry = (y % rh) / rh
        offset = (cw * 0.5) if (row % 2 == 1) else 0.0
        for x in range(size):
            xs = (x + offset) % size
            col = int(xs // cw) % cols
            rx = (xs % cw) / cw
            is_mortar = (ry < 0.11 or ry > 0.94 or rx < 0.05 or rx > 0.97)
            grain = rng.uniform(-7, 7)
            idx = (y * size + x) * 3
            if is_mortar:
                c = 138 + grain * 0.6
                albedo[idx] = clamp_u8(c)
                albedo[idx + 1] = clamp_u8(c - 4)
                albedo[idx + 2] = clamp_u8(c - 10)
                hmap[y * size + x] = 0.20 + grain * 0.005
            else:
                tone = brick_tones[row][col]
                albedo[idx] = clamp_u8(136 + tone + grain)
                albedo[idx + 1] = clamp_u8(76 + tone * 0.65 + grain * 0.7)
                albedo[idx + 2] = clamp_u8(58 + tone * 0.5 + grain * 0.6)
                hmap[y * size + x] = 0.85 + grain * 0.008

    write_png(os.path.join(OUT_DIR, "acorn_brick_albedo.png"), size, size, albedo)
    write_png(os.path.join(OUT_DIR, "acorn_brick_normal.png"), size, size, height_to_normal(hmap, size, size, 3.2))


def gen_stucco(size: int = 256):
    rng = random.Random(2026)
    albedo = bytearray(size * size * 3)
    hmap = [0.5] * (size * size)
    for y in range(size):
        band = math.sin(y * 2.0 * math.pi / size * 4.0) * 3.0
        for x in range(size):
            n = rng.uniform(-9, 9) + band
            idx = (y * size + x) * 3
            albedo[idx] = clamp_u8(178 + n)
            albedo[idx + 1] = clamp_u8(165 + n * 0.95)
            albedo[idx + 2] = clamp_u8(144 + n * 0.9)
            hmap[y * size + x] = 0.5 + (n / 40.0)
    write_png(os.path.join(OUT_DIR, "acorn_stucco_albedo.png"), size, size, albedo)
    write_png(os.path.join(OUT_DIR, "acorn_stucco_normal.png"), size, size, height_to_normal(hmap, size, size, 1.4))


def gen_asphalt(size: int = 256):
    rng = random.Random(7701)
    albedo = bytearray(size * size * 3)
    hmap = [0.5] * (size * size)
    for y in range(size):
        for x in range(size):
            g = rng.uniform(-14, 14)
            speck = 18 if rng.random() < 0.04 else 0
            base = 44 + g + speck
            idx = (y * size + x) * 3
            albedo[idx] = clamp_u8(base)
            albedo[idx + 1] = clamp_u8(base + 1)
            albedo[idx + 2] = clamp_u8(base + 4)
            hmap[y * size + x] = 0.5 + (g + speck) * 0.012
    write_png(os.path.join(OUT_DIR, "west_asphalt_albedo.png"), size, size, albedo)
    write_png(os.path.join(OUT_DIR, "west_asphalt_normal.png"), size, size, height_to_normal(hmap, size, size, 2.2))


def gen_sidewalk(size: int = 256):
    rng = random.Random(8802)
    albedo = bytearray(size * size * 3)
    hmap = [0.8] * (size * size)
    for y in range(size):
        sy = y % 128
        for x in range(size):
            sx = x % 128
            seam = (sx < 3 or sy < 3)
            g = rng.uniform(-8, 8)
            idx = (y * size + x) * 3
            if seam:
                c = 82 + g * 0.5
                albedo[idx] = clamp_u8(c)
                albedo[idx + 1] = clamp_u8(c)
                albedo[idx + 2] = clamp_u8(c - 2)
                hmap[y * size + x] = 0.25
            else:
                c = 152 + g
                albedo[idx] = clamp_u8(c)
                albedo[idx + 1] = clamp_u8(c - 2)
                albedo[idx + 2] = clamp_u8(c - 6)
                hmap[y * size + x] = 0.8 + g * 0.008
    write_png(os.path.join(OUT_DIR, "west_sidewalk_albedo.png"), size, size, albedo)
    write_png(os.path.join(OUT_DIR, "west_sidewalk_normal.png"), size, size, height_to_normal(hmap, size, size, 2.4))


def gen_lawn(size: int = 256):
    rng = random.Random(9903)
    albedo = bytearray(size * size * 3)
    for y in range(size):
        for x in range(size):
            g = rng.uniform(-16, 16)
            idx = (y * size + x) * 3
            albedo[idx] = clamp_u8(62 + g * 0.6)
            albedo[idx + 1] = clamp_u8(94 + g)
            albedo[idx + 2] = clamp_u8(48 + g * 0.5)
    write_png(os.path.join(OUT_DIR, "west_lawn_albedo.png"), size, size, albedo)


if __name__ == "__main__":
    gen_brick(256)
    gen_stucco(256)
    gen_asphalt(256)
    gen_sidewalk(256)
    gen_lawn(256)
    print("WEST_OAKLAND_PBR_TEXTURES_OK:", OUT_DIR)
