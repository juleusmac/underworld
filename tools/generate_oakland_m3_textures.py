#!/usr/bin/env python3
"""
Deterministic procedural PBR texture generator for THE UNDERWORLD Phase 4 M3 Visual Prototype.
Pure Python standard-library implementation (zero external deps): generates seamless tileable
Albedo, Tangent-Space Normal, Roughness, Emission, and Alpha-cutout PNG maps under
assets/textures/oakland_m3/ tuned for Godot 4.7.2 gl_compatibility.
"""

import math
import os
import struct
import zlib


def clamp_u8(v: float) -> int:
    if v <= 0.0:
        return 0
    if v >= 255.0:
        return 255
    return int(v + 0.5)


def hash2(ix: int, iy: int, seed: int) -> float:
    n = (ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFFFF) / 16777216.0


def tile_value_noise(x: int, y: int, size: int, freq: int, seed: int) -> float:
    fx = (x / size) * freq
    fy = (y / size) * freq
    x0 = int(math.floor(fx)) % freq
    y0 = int(math.floor(fy)) % freq
    x1 = (x0 + 1) % freq
    y1 = (y0 + 1) % freq
    tx = fx - math.floor(fx)
    ty = fy - math.floor(fy)
    tx = tx * tx * (3.0 - 2.0 * tx)
    ty = ty * ty * (3.0 - 2.0 * ty)
    v00 = hash2(x0, y0, seed)
    v10 = hash2(x1, y0, seed)
    v01 = hash2(x0, y1, seed)
    v11 = hash2(x1, y1, seed)
    a = v00 + (v10 - v00) * tx
    b = v01 + (v11 - v01) * tx
    return a + (b - a) * ty


def make_noise_field(size: int, octaves: list[tuple[int, float]], seed: int) -> list[float]:
    total_w = sum(w for _, w in octaves) or 1.0
    out = [0.0] * (size * size)
    for freq, w in octaves:
        wn = w / total_w
        # Precompute row/col wrapping indices for fast seamless bilinear lookup
        xs = [(i / size) * freq for i in range(size)]
        x0s = [int(math.floor(v)) % freq for v in xs]
        x1s = [(x0 + 1) % freq for x0 in x0s]
        txs = [(v - math.floor(v)) for v in xs]
        txs = [t * t * (3.0 - 2.0 * t) for t in txs]
        for y in range(size):
            fy = (y / size) * freq
            y0 = int(math.floor(fy)) % freq
            y1 = (y0 + 1) % freq
            ty = fy - math.floor(fy)
            ty = ty * ty * (3.0 - 2.0 * ty)
            row_off = y * size
            for x in range(size):
                x0 = x0s[x]
                x1 = x1s[x]
                tx = txs[x]
                v00 = hash2(x0, y0, seed + freq * 17)
                v10 = hash2(x1, y0, seed + freq * 17)
                v01 = hash2(x0, y1, seed + freq * 17)
                v11 = hash2(x1, y1, seed + freq * 17)
                a = v00 + (v10 - v00) * tx
                b = v01 + (v11 - v01) * tx
                out[row_off + x] += (a + (b - a) * ty) * wn
    return out


def _png_chunk(tag: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(tag + data) & 0xFFFFFFFF
    return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", crc)


def write_png_rgba(path: str, w: int, h: int, buf: bytearray) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    raw_rows = bytearray()
    stride = w * 4
    for y in range(h):
        raw_rows.append(0)  # filter type 0
        raw_rows.extend(buf[y * stride:(y + 1) * stride])
    compressed = zlib.compress(bytes(raw_rows), level=6)
    ihdr = struct.pack("!IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png_bytes = (
        b"\x89PNG\r\n\x1a\n"
        + _png_chunk(b"IHDR", ihdr)
        + _png_chunk(b"IDAT", compressed)
        + _png_chunk(b"IEND", b"")
    )
    with open(path, "wb") as f:
        f.write(png_bytes)


def height_to_normal_rgba(hfield: list[float], w: int, h: int, strength: float = 2.6, wrap: bool = True) -> bytearray:
    buf = bytearray(w * h * 4)
    for y in range(h):
        ym = (y - 1) % h if wrap else max(0, y - 1)
        yp = (y + 1) % h if wrap else min(h - 1, y + 1)
        for x in range(w):
            xm = (x - 1) % w if wrap else max(0, x - 1)
            xp = (x + 1) % w if wrap else min(w - 1, x + 1)
            hl = hfield[y * w + xm]
            hr = hfield[y * w + xp]
            hu = hfield[ym * w + x]
            hd = hfield[yp * w + x]
            dx = (hl - hr) * strength
            dy = (hu - hd) * strength
            nz = 1.0
            inv_len = 1.0 / math.sqrt(dx * dx + dy * dy + nz * nz)
            nx = (dx * inv_len) * 0.5 + 0.5
            ny = (dy * inv_len) * 0.5 + 0.5
            nzz = (nz * inv_len) * 0.5 + 0.5
            idx = (y * w + x) * 4
            buf[idx] = clamp_u8(nx * 255.0)
            buf[idx + 1] = clamp_u8(ny * 255.0)
            buf[idx + 2] = clamp_u8(nzz * 255.0)
            buf[idx + 3] = 255
    return buf


def gen_asphalt(out_dir: str) -> None:
    s = 512
    macro = make_noise_field(s, [(3, 0.45), (9, 0.35), (24, 0.20)], seed=101)
    patch = make_noise_field(s, [(2, 0.65), (6, 0.35)], seed=139)
    fine = make_noise_field(s, [(64, 0.52), (128, 0.48)], seed=107)
    alb = bytearray(s * s * 4)
    rgh = bytearray(s * s * 4)
    hmap = [0.0] * (s * s)
    for y in range(s):
        v_frac = y / s
        for x in range(s):
            u = x / s
            p = y * s + x
            # Isotropic broad wear / subtle localized patching (no straight 1D repeating bands)
            p_val = patch[p]
            wear = max(0.0, (p_val - 0.56) * 2.1)
            speck = hash2(x, y, 503)
            grain = fine[p] * 0.72 + (1.0 if speck > 0.87 else (0.0 if speck < 0.08 else 0.45)) * 0.28
            # Sparse winding organic tar-sealed micro-cracks (localized fade so they never tile as grid lines)
            ang_u = 0.36 + 0.08 * math.sin(v_frac * math.tau + macro[p] * 5.2)
            env_fade = math.exp(-((v_frac - 0.5) / 0.24) ** 2)
            crack_d = abs(u - ang_u)
            crack = max(0.0, 1.0 - crack_d / 0.0045) * (0.35 + 0.65 * macro[p]) * env_fade

            base = 0.132 + (macro[p] - 0.5) * 0.042 + (p_val - 0.5) * 0.024 + (grain - 0.5) * 0.072
            if speck > 0.905:
                base += 0.052  # pale silica aggregate fleck
            elif speck < 0.065:
                base -= 0.042
            base *= (1.0 - wear * 0.12)
            base *= (1.0 - crack * 0.48)

            r = clamp_u8(base * 255.0 * 0.97)
            g = clamp_u8(base * 255.0 * 0.99)
            b = clamp_u8(base * 255.0 * 1.04)
            idx = p * 4
            alb[idx:idx + 4] = bytes((r, g, b, 255))

            rough_val = 0.89 - wear * 0.24 - crack * 0.20 + (grain - 0.5) * 0.14
            rv = clamp_u8(rough_val * 255.0)
            rgh[idx:idx + 4] = bytes((rv, rv, rv, 255))

            hmap[p] = 0.5 + (grain - 0.5) * 0.55 - crack * 0.32 + (macro[p] - 0.5) * 0.24

    write_png_rgba(f"{out_dir}/asphalt_albedo.png", s, s, alb)
    write_png_rgba(f"{out_dir}/asphalt_roughness.png", s, s, rgh)
    write_png_rgba(f"{out_dir}/asphalt_normal.png", s, s, height_to_normal_rgba(hmap, s, s, 2.6))


def gen_concrete_sidewalk(out_dir: str) -> None:
    s = 512
    macro = make_noise_field(s, [(4, 0.5), (16, 0.35), (48, 0.15)], seed=202)
    broom = make_noise_field(s, [(96, 0.7), (192, 0.3)], seed=211)
    alb = bytearray(s * s * 4)
    rgh = bytearray(s * s * 4)
    hmap = [0.0] * (s * s)
    slabs = 4
    step = s // slabs
    for y in range(s):
        sy = y // step
        ly = y % step
        for x in range(s):
            sx = x // step
            lx = x % step
            p = y * s + x
            slab_tint = (hash2(sx, sy, 313) - 0.5) * 0.06
            # Recessed control joint lines (4px groove)
            joint_d = min(lx, step - lx, ly, step - ly)
            joint = max(0.0, 1.0 - joint_d / 3.2)
            # Directional brushed finish
            brushed = math.sin(x * 1.15 + broom[p] * 2.5) * 0.015 + (broom[p] - 0.5) * 0.05
            base = 0.58 + slab_tint + (macro[p] - 0.5) * 0.07 + brushed - joint * 0.24
            r = clamp_u8(base * 255.0 * 1.01)
            g = clamp_u8(base * 255.0 * 1.00)
            b = clamp_u8(base * 255.0 * 0.96)
            idx = p * 4
            alb[idx:idx + 4] = bytes((r, g, b, 255))
            rv = clamp_u8((0.84 + (macro[p] - 0.5) * 0.12 - joint * 0.05) * 255.0)
            rgh[idx:idx + 4] = bytes((rv, rv, rv, 255))
            hmap[p] = 0.6 + brushed * 1.2 + (macro[p] - 0.5) * 0.2 - joint * 0.75

    write_png_rgba(f"{out_dir}/sidewalk_concrete_albedo.png", s, s, alb)
    write_png_rgba(f"{out_dir}/sidewalk_concrete_roughness.png", s, s, rgh)
    write_png_rgba(f"{out_dir}/sidewalk_concrete_normal.png", s, s, height_to_normal_rgba(hmap, s, s, 2.4))


def gen_curb_concrete(out_dir: str) -> None:
    s = 256
    macro = make_noise_field(s, [(6, 0.5), (24, 0.35), (64, 0.15)], seed=250)
    alb = bytearray(s * s * 4)
    hmap = [0.0] * (s * s)
    for y in range(s):
        v = y / s
        for x in range(s):
            p = y * s + x
            saw_cut = max(0.0, 1.0 - min(x % 128, 128 - (x % 128)) / 2.2)
            base = 0.55 + (macro[p] - 0.5) * 0.09 - saw_cut * 0.20 - (0.06 if v > 0.75 else 0.0)
            idx = p * 4
            alb[idx:idx + 4] = bytes((clamp_u8(base * 255), clamp_u8(base * 253), clamp_u8(base * 245), 255))
            hmap[p] = 0.5 + (macro[p] - 0.5) * 0.35 - saw_cut * 0.55
    write_png_rgba(f"{out_dir}/curb_concrete_albedo.png", s, s, alb)
    write_png_rgba(f"{out_dir}/curb_concrete_normal.png", s, s, height_to_normal_rgba(hmap, s, s, 2.2))


def gen_ada_tactile(out_dir: str) -> None:
    s = 256
    macro = make_noise_field(s, [(8, 0.6), (32, 0.4)], seed=277)
    alb = bytearray(s * s * 4)
    hmap = [0.0] * (s * s)
    domes = 8
    cell = s / domes
    for y in range(s):
        for x in range(s):
            p = y * s + x
            cx = (x % cell) / cell - 0.5
            cy = (y % cell) / cell - 0.5
            dist = math.sqrt(cx * cx + cy * cy)
            dome = max(0.0, 1.0 - (dist / 0.28) ** 2) if dist < 0.28 else 0.0
            shade = 0.85 + dome * 0.18 + (macro[p] - 0.5) * 0.06
            idx = p * 4
            alb[idx:idx + 4] = bytes((clamp_u8(225 * shade), clamp_u8(168 * shade), clamp_u8(26 * shade), 255))
            hmap[p] = 0.2 + dome * 0.78
    write_png_rgba(f"{out_dir}/ada_tactile_albedo.png", s, s, alb)
    write_png_rgba(f"{out_dir}/ada_tactile_normal.png", s, s, height_to_normal_rgba(hmap, s, s, 4.2))


def gen_brick_set(out_dir: str, prefix: str, palette: list[tuple[float, float, float]], mortar_rgb: tuple[float, float, float], seed: int) -> None:
    s = 512
    macro = make_noise_field(s, [(4, 0.5), (16, 0.3), (64, 0.2)], seed=seed)
    alb = bytearray(s * s * 4)
    rgh = bytearray(s * s * 4)
    hmap = [0.0] * (s * s)
    courses = 16
    cols = 6
    ch = s / courses
    cw = s / cols
    mw = 3.0
    for y in range(s):
        row = int(y / ch)
        ry = y - row * ch
        offset = (cw * 0.5) if (row % 2 == 1) else 0.0
        for x in range(s):
            p = y * s + x
            xm = (x + offset) % s
            col = int(xm / cw)
            rx = xm - col * cw
            is_mortar = (ry < mw * 0.5) or (ry > ch - mw * 0.5) or (rx < mw * 0.5) or (rx > cw - mw * 0.5)
            idx = p * 4
            if is_mortar:
                n = (macro[p] - 0.5) * 0.08
                alb[idx:idx + 4] = bytes((
                    clamp_u8((mortar_rgb[0] + n) * 255.0),
                    clamp_u8((mortar_rgb[1] + n) * 255.0),
                    clamp_u8((mortar_rgb[2] + n) * 255.0),
                    255
                ))
                rv = clamp_u8(0.95 * 255.0)
                rgh[idx:idx + 4] = bytes((rv, rv, rv, 255))
                hmap[p] = 0.15 + (macro[p] - 0.5) * 0.15
            else:
                pick = int(hash2(col, row, seed + 19) * len(palette)) % len(palette)
                br, bg, bb = palette[pick]
                brick_var = (hash2(col * 3, row * 7, seed + 41) - 0.5) * 0.06
                tex = (macro[p] - 0.5) * 0.09 + (hash2(x, y, seed + 97) - 0.5) * 0.04
                bevel_x = min(rx - mw * 0.5, cw - mw * 0.5 - rx) / 4.0
                bevel_y = min(ry - mw * 0.5, ch - mw * 0.5 - ry) / 4.0
                bevel = max(0.0, min(1.0, min(bevel_x, bevel_y)))
                alb[idx:idx + 4] = bytes((
                    clamp_u8((br + brick_var + tex) * 255.0),
                    clamp_u8((bg + brick_var + tex) * 255.0),
                    clamp_u8((bb + brick_var + tex) * 255.0),
                    255
                ))
                rv = clamp_u8((0.83 + (macro[p] - 0.5) * 0.10) * 255.0)
                rgh[idx:idx + 4] = bytes((rv, rv, rv, 255))
                hmap[p] = 0.25 + bevel * 0.65 + (macro[p] - 0.5) * 0.20

    write_png_rgba(f"{out_dir}/{prefix}_albedo.png", s, s, alb)
    write_png_rgba(f"{out_dir}/{prefix}_roughness.png", s, s, rgh)
    write_png_rgba(f"{out_dir}/{prefix}_normal.png", s, s, height_to_normal_rgba(hmap, s, s, 3.2))


def gen_limestone_panels(out_dir: str) -> None:
    s = 512
    macro = make_noise_field(s, [(4, 0.55), (16, 0.30), (48, 0.15)], seed=404)
    vein = make_noise_field(s, [(8, 0.6), (24, 0.4)], seed=419)
    alb = bytearray(s * s * 4)
    hmap = [0.0] * (s * s)
    pw, ph = 128, 85
    for y in range(s):
        row = y // ph
        ry = y % ph
        for x in range(s):
            col = x // pw
            rx = x % pw
            p = y * s + x
            reveal = min(rx, pw - rx, ry, ph - ry) < 2
            panel_shift = (hash2(col, row, 433) - 0.5) * 0.045
            stone = 0.70 + panel_shift + (macro[p] - 0.5) * 0.06 + (vein[p] - 0.5) * 0.04
            idx = p * 4
            if reveal:
                alb[idx:idx + 4] = bytes((72, 70, 66, 255))
                hmap[p] = 0.12
            else:
                alb[idx:idx + 4] = bytes((clamp_u8(stone * 255), clamp_u8(stone * 246), clamp_u8(stone * 228), 255))
                hmap[p] = 0.75 + (macro[p] - 0.5) * 0.15
    write_png_rgba(f"{out_dir}/limestone_panel_albedo.png", s, s, alb)
    write_png_rgba(f"{out_dir}/limestone_panel_normal.png", s, s, height_to_normal_rgba(hmap, s, s, 2.6))


def gen_metal_cladding(out_dir: str) -> None:
    s = 256
    fine = make_noise_field(s, [(16, 0.6), (64, 0.4)], seed=505)
    alb = bytearray(s * s * 4)
    rgh = bytearray(s * s * 4)
    hmap = [0.0] * (s * s)
    ribs = 16
    rw = s / ribs
    for y in range(s):
        for x in range(s):
            p = y * s + x
            u = (x % rw) / rw
            prof = 1.0 if (0.18 < u < 0.72) else 0.35
            edge = abs(u - 0.18) < 0.08 or abs(u - 0.72) < 0.08
            base = 0.22 + prof * 0.05 + (fine[p] - 0.5) * 0.03 - (0.04 if edge else 0.0)
            idx = p * 4
            alb[idx:idx + 4] = bytes((clamp_u8(base * 238), clamp_u8(base * 246), clamp_u8(base * 260), 255))
            rv = clamp_u8((0.40 + (1.0 - prof) * 0.15 + (fine[p] - 0.5) * 0.08) * 255)
            rgh[idx:idx + 4] = bytes((rv, rv, rv, 255))
            hmap[p] = 0.25 + prof * 0.65
    write_png_rgba(f"{out_dir}/metal_cladding_albedo.png", s, s, alb)
    write_png_rgba(f"{out_dir}/metal_cladding_roughness.png", s, s, rgh)
    write_png_rgba(f"{out_dir}/metal_cladding_normal.png", s, s, height_to_normal_rgba(hmap, s, s, 3.0))


def gen_roof_membrane(out_dir: str) -> None:
    s = 256
    grain = make_noise_field(s, [(8, 0.4), (32, 0.3), (96, 0.3)], seed=606)
    alb = bytearray(s * s * 4)
    hmap = [0.0] * (s * s)
    for y in range(s):
        seam_y = (y % 64) < 2
        for x in range(s):
            p = y * s + x
            base = 0.25 + (grain[p] - 0.5) * 0.08 - (0.05 if seam_y else 0.0)
            idx = p * 4
            alb[idx:idx + 4] = bytes((clamp_u8(base * 250), clamp_u8(base * 248), clamp_u8(base * 245), 255))
            hmap[p] = 0.45 + (grain[p] - 0.5) * 0.45 - (0.25 if seam_y else 0.0)
    write_png_rgba(f"{out_dir}/roof_tpo_albedo.png", s, s, alb)
    write_png_rgba(f"{out_dir}/roof_tpo_normal.png", s, s, height_to_normal_rgba(hmap, s, s, 2.0))


def gen_drain_and_manhole(out_dir: str) -> None:
    # 1. Slotted gutter storm drain grate
    s = 256
    alb = bytearray(s * s * 4)
    hmap = [0.0] * (s * s)
    noise = make_noise_field(s, [(16, 0.5), (64, 0.5)], seed=701)
    for y in range(s):
        for x in range(s):
            p = y * s + x
            border = x < 18 or x > s - 18 or y < 18 or y > s - 18 or (122 < x < 134)
            slot = (not border) and ((y % 24) >= 8) and ((y % 24) <= 18) and (26 < x < 116 or 140 < x < 230)
            idx = p * 4
            if slot:
                alb[idx:idx + 4] = bytes((14, 15, 17, 255))
                hmap[p] = 0.0
            else:
                v = 0.22 + (noise[p] - 0.5) * 0.07
                alb[idx:idx + 4] = bytes((clamp_u8(v * 255), clamp_u8(v * 250), clamp_u8(v * 240), 255))
                hmap[p] = 0.85
    write_png_rgba(f"{out_dir}/storm_drain_albedo.png", s, s, alb)
    write_png_rgba(f"{out_dir}/storm_drain_normal.png", s, s, height_to_normal_rgba(hmap, s, s, 3.8, wrap=False))

    # 2. Circular municipal cast-iron manhole cover
    alb2 = bytearray(s * s * 4)
    hmap2 = [0.0] * (s * s)
    for y in range(s):
        dy = (y - 127.5) / 124.0
        for x in range(s):
            dx = (x - 127.5) / 124.0
            r = math.sqrt(dx * dx + dy * dy)
            p = y * s + x
            idx = p * 4
            if r > 0.98:
                alb2[idx:idx + 4] = bytes((0, 0, 0, 0))
                hmap2[p] = 0.0
            else:
                ring = (0.86 < r < 0.94) or (0.50 < r < 0.55)
                lug = ((abs(dx) * 8.0) % 1.0 > 0.65) and ((abs(dy) * 8.0) % 1.0 > 0.65) and r < 0.82
                v = 0.19 + (noise[p] - 0.5) * 0.06 + (0.04 if (ring or lug) else 0.0)
                alb2[idx:idx + 4] = bytes((clamp_u8(v * 260), clamp_u8(v * 248), clamp_u8(v * 238), 255))
                hmap2[p] = 0.80 if (ring or lug) else 0.45
    write_png_rgba(f"{out_dir}/manhole_albedo.png", s, s, alb2)
    write_png_rgba(f"{out_dir}/manhole_normal.png", s, s, height_to_normal_rgba(hmap2, s, s, 3.5, wrap=False))


def gen_road_arrows(out_dir: str) -> None:
    s = 256
    noise = make_noise_field(s, [(16, 0.6), (48, 0.4)], seed=808)

    def save_arrow(name: str, mode: str) -> None:
        buf = bytearray(s * s * 4)
        for y in range(s):
            v = y / s  # 0 top -> 1 bottom
            for x in range(s):
                u = x / s
                p = y * s + x
                in_shape = False
                # Stem centered at u=0.5 for straight; shifted for turn arrows
                if mode == "straight":
                    if 0.42 <= u <= 0.58 and 0.34 <= v <= 0.88:
                        in_shape = True
                    if 0.12 <= v < 0.36:
                        half_w = (v - 0.12) * (0.24 / 0.24)
                        if abs(u - 0.5) <= half_w:
                            in_shape = True
                elif mode == "left":
                    if 0.56 <= u <= 0.72 and 0.32 <= v <= 0.88:
                        in_shape = True
                    if 0.32 <= u <= 0.72 and 0.24 <= v <= 0.38:
                        in_shape = True
                    if 0.14 <= u < 0.34:
                        half_h = (u - 0.14) * (0.18 / 0.20)
                        if abs(v - 0.31) <= half_h:
                            in_shape = True
                elif mode == "straight_right":
                    if 0.32 <= u <= 0.46 and 0.34 <= v <= 0.88:
                        in_shape = True
                    if 0.12 <= v < 0.36 and abs(u - 0.39) <= (v - 0.12) * 0.90:
                        in_shape = True
                    if 0.46 <= u <= 0.68 and 0.48 <= v <= 0.62:
                        in_shape = True
                    if 0.66 < u <= 0.86 and abs(v - 0.55) <= (0.86 - u) * 0.85:
                        in_shape = True
                alpha = 0
                if in_shape:
                    wear = 1.0 if noise[p] > 0.22 else 0.35
                    alpha = clamp_u8(232 * wear)
                idx = p * 4
                buf[idx:idx + 4] = bytes((238, 240, 236, alpha))
        write_png_rgba(f"{out_dir}/{name}.png", s, s, buf)

    save_arrow("road_arrow_straight", "straight")
    save_arrow("road_arrow_left", "left")
    save_arrow("road_arrow_straight_right", "straight_right")


def gen_interior_windows(out_dir: str) -> None:
    s = 512
    noise = make_noise_field(s, [(8, 0.5), (32, 0.5)], seed=909)
    lit_alb = bytearray(s * s * 4)
    lit_emi = bytearray(s * s * 4)
    dark_alb = bytearray(s * s * 4)
    # 2x2 room atlas inside one 512x512 sheet so UV offsets vary across floors & bays
    for y in range(s):
        row = y // 256
        ry = (y % 256) / 256.0  # 0 top ceiling -> 1 floor
        for x in range(s):
            col = x // 256
            rx = (x % 256) / 256.0
            p = y * s + x
            idx = p * 4
            seed_id = row * 2 + col

            # Modern ceiling light strips & soft vertical depth room falloff
            ceil_glow = max(0.0, 1.0 - (ry / 0.26))
            light_panel = 1.0 if (0.04 < ry < 0.14 and (0.20 < rx < 0.42 or 0.58 < rx < 0.80)) else 0.0
            # Venetian blinds on top 35% of office/apartment quadrant 1 & 2
            blind = 0.0
            if seed_id in (0, 2) and ry < 0.42:
                if int(ry * 54) % 2 == 0:
                    blind = 0.55
            # Silhouette furniture / shelving at lower 38%
            furn = 0.0
            if ry > 0.62:
                if (0.14 < rx < 0.34 and ry > 0.68) or (0.62 < rx < 0.86 and ry > 0.72):
                    furn = 0.75
            # Warm tungsten vs clean modern studio 4000K neutral tint per cell
            warm = 1.0 if seed_id in (1, 2) else 0.45
            lum = (0.34 + 0.55 * ceil_glow + 0.42 * light_panel + (noise[p] - 0.5) * 0.08) * (1.0 - blind * 0.62) * (1.0 - furn * 0.78)
            lum = max(0.05, min(1.0, lum))

            er = clamp_u8(lum * (255.0 if warm > 0.6 else 225.0))
            eg = clamp_u8(lum * (205.0 if warm > 0.6 else 212.0))
            eb = clamp_u8(lum * (128.0 if warm > 0.6 else 188.0))
            lit_alb[idx:idx + 4] = bytes((clamp_u8(er * 0.45), clamp_u8(eg * 0.45), clamp_u8(eb * 0.50), 255))
            lit_emi[idx:idx + 4] = bytes((er, eg, eb, 255))

            # Unlit / daytime shadowed interior room (deep architectural slate-teal blinds & interior wall)
            dlum = 0.08 + 0.06 * (1.0 - ry) - 0.03 * furn - 0.02 * blind
            dark_alb[idx:idx + 4] = bytes((clamp_u8(dlum * 195), clamp_u8(dlum * 225), clamp_u8(dlum * 255), 255))

    write_png_rgba(f"{out_dir}/window_interior_lit_albedo.png", s, s, lit_alb)
    write_png_rgba(f"{out_dir}/window_interior_lit_emission.png", s, s, lit_emi)
    write_png_rgba(f"{out_dir}/window_interior_dark_albedo.png", s, s, dark_alb)


def gen_tree_textures(out_dir: str) -> None:
    # Bark
    s = 256
    grain = make_noise_field(s, [(6, 0.45), (24, 0.35), (64, 0.20)], seed=1001)
    bark_alb = bytearray(s * s * 4)
    bark_h = [0.0] * (s * s)
    for y in range(s):
        for x in range(s):
            p = y * s + x
            furrow = math.sin((x / s) * math.tau * 10.0 + grain[p] * 4.0) * 0.5 + 0.5
            v = 0.24 + furrow * 0.14 + (grain[p] - 0.5) * 0.08
            idx = p * 4
            bark_alb[idx:idx + 4] = bytes((clamp_u8(v * 255), clamp_u8(v * 215), clamp_u8(v * 175), 255))
            bark_h[p] = furrow * 0.7 + grain[p] * 0.3
    write_png_rgba(f"{out_dir}/tree_bark_albedo.png", s, s, bark_alb)
    write_png_rgba(f"{out_dir}/tree_bark_normal.png", s, s, height_to_normal_rgba(bark_h, s, s, 3.0))

    # Leaf cluster alpha card (organic layered botanical leaves + woody twigs + sunlit vein shading)
    ls = 256
    leaf_buf = bytearray(ls * ls * 4)
    rng_n = make_noise_field(ls, [(12, 0.6), (32, 0.4)], seed=1025)
    leaves = []
    for i in range(88):
        ang = hash2(i, 1, 1103) * math.tau
        rad = math.sqrt(hash2(i, 2, 1103)) * 0.38
        cx = 0.5 + math.cos(ang) * rad
        cy = 0.49 + math.sin(ang) * rad
        rot = ang + (hash2(i, 3, 1103) - 0.5) * 1.25
        rx = 0.068 + hash2(i, 4, 1103) * 0.052
        ry = 0.032 + hash2(i, 5, 1103) * 0.022
        tone = hash2(i, 6, 1103)
        sun_lift = 1.0 if cy < 0.48 else 0.84
        leaves.append((cx, cy, math.cos(rot), math.sin(rot), rx, ry, tone * sun_lift))

    branches = [
        (0.50, 0.94, 0.50, 0.46, 0.016),
        (0.50, 0.68, 0.31, 0.44, 0.010),
        (0.50, 0.64, 0.69, 0.41, 0.010),
        (0.50, 0.52, 0.38, 0.28, 0.008),
        (0.50, 0.50, 0.63, 0.27, 0.008),
    ]

    for y in range(ls):
        v = y / ls
        for x in range(ls):
            u = x / ls
            p = y * ls + x
            hit_leaf = False
            best_tone = 0.5
            vein = 0.0
            for cx, cy, ca, sa, rx, ry, tone in leaves:
                dx = u - cx
                dy = v - cy
                lx = (dx * ca + dy * sa) / rx
                ly = (-dx * sa + dy * ca) / ry
                # Tapered pointed leaf silhouette
                width_taper = max(0.28, 1.0 - 0.42 * lx * lx)
                if lx * lx + (ly / width_taper) ** 2 <= 1.0:
                    hit_leaf = True
                    best_tone = tone
                    vein = 1.0 - min(1.0, abs(ly) * 5.5)
            hit_twig = False
            for ax, ay, bx, by, tw in branches:
                vx_b = bx - ax
                vy_b = by - ay
                denom = max(1e-6, vx_b * vx_b + vy_b * vy_b)
                t = max(0.0, min(1.0, ((u - ax) * vx_b + (v - ay) * vy_b) / denom))
                px_b = ax + vx_b * t
                py_b = ay + vy_b * t
                if math.hypot(u - px_b, v - py_b) <= tw:
                    hit_twig = True
                    break
            idx = p * 4
            if hit_leaf:
                shade = 0.68 + best_tone * 0.48 + (rng_n[p] - 0.5) * 0.16 + vein * 0.12
                r = clamp_u8((46 + best_tone * 18) * shade)
                g = clamp_u8((88 + best_tone * 28) * shade)
                b = clamp_u8((38 + best_tone * 10) * shade)
                leaf_buf[idx:idx + 4] = bytes((r, g, b, 255))
            elif hit_twig:
                t_shade = 0.85 + (rng_n[p] - 0.5) * 0.25
                leaf_buf[idx:idx + 4] = bytes((clamp_u8(84 * t_shade), clamp_u8(66 * t_shade), clamp_u8(50 * t_shade), 255))
            else:
                leaf_buf[idx:idx + 4] = bytes((48, 80, 40, 0))
    write_png_rgba(f"{out_dir}/tree_foliage_albedo.png", ls, ls, leaf_buf)


def main() -> None:
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_dir = os.path.join(root, "assets", "textures", "oakland_m3")
    os.makedirs(out_dir, exist_ok=True)
    gen_asphalt(out_dir)
    gen_concrete_sidewalk(out_dir)
    gen_curb_concrete(out_dir)
    gen_ada_tactile(out_dir)
    gen_brick_set(
        out_dir,
        "brick_oakland_red",
        [(0.48, 0.21, 0.16), (0.42, 0.18, 0.14), (0.54, 0.25, 0.18), (0.36, 0.16, 0.13)],
        (0.42, 0.40, 0.37),
        seed=301,
    )
    gen_brick_set(
        out_dir,
        "brick_charcoal",
        [(0.15, 0.16, 0.19), (0.19, 0.20, 0.23), (0.12, 0.13, 0.16), (0.22, 0.23, 0.26)],
        (0.10, 0.11, 0.12),
        seed=355,
    )
    gen_limestone_panels(out_dir)
    gen_metal_cladding(out_dir)
    gen_roof_membrane(out_dir)
    gen_drain_and_manhole(out_dir)
    gen_road_arrows(out_dir)
    gen_interior_windows(out_dir)
    gen_tree_textures(out_dir)
    print(f"Generated M3 PBR texture set in {out_dir}")


if __name__ == "__main__":
    main()
