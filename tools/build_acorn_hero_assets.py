import math
import os
import random
import struct
import zlib

TEX_DIR = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo\assets\textures\west_oakland"
MOD_DIR = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo\assets\models\west_oakland"
os.makedirs(TEX_DIR, exist_ok=True)
os.makedirs(MOD_DIR, exist_ok=True)


def clamp_u8(v: float) -> int:
    return max(0, min(255, int(round(v))))


def write_png_rgba(path: str, w: int, h: int, rgba: bytearray):
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw = bytearray()
    stride = w * 4
    for y in range(h):
        raw.append(0)
        raw.extend(rgba[y * stride : (y + 1) * stride])
    ihdr = struct.pack("!IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def write_png_rgb(path: str, w: int, h: int, rgb: bytearray):
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw = bytearray()
    stride = w * 3
    for y in range(h):
        raw.append(0)
        raw.extend(rgb[y * stride : (y + 1) * stride])
    ihdr = struct.pack("!IIBBBBB", w, h, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def height_to_normal(hmap, w: int, h: int, strength: float = 1.6) -> bytearray:
    out = bytearray(w * h * 3)
    for y in range(h):
        ym = (y - 1) % h
        yp = (y + 1) % h
        for x in range(w):
            xm = (x - 1) % w
            xp = (x + 1) % w
            dx = (hmap[y * w + xp] - hmap[y * w + xm]) * strength
            dy = (hmap[yp * w + x] - hmap[ym * w + x]) * strength
            nx, ny, nz = -dx, -dy, 1.0
            inv = 1.0 / math.sqrt(nx * nx + ny * ny + nz * nz)
            idx = (y * w + x) * 3
            out[idx] = clamp_u8((nx * inv * 0.5 + 0.5) * 255.0)
            out[idx + 1] = clamp_u8((ny * inv * 0.5 + 0.5) * 255.0)
            out[idx + 2] = clamp_u8((nz * inv * 0.5 + 0.5) * 255.0)
    return out


# ------------------------------------------------------------------------------
# 1. Clean Smooth Value-Noise PBR Textures (512x512, ZERO salt-and-pepper grain!)
# ------------------------------------------------------------------------------

def make_smooth_noise(w: int, h: int, grid_n: int, seed: int):
    rng = random.Random(seed)
    g = [[rng.random() for _ in range(grid_n)] for _ in range(grid_n)]
    out = [0.0] * (w * h)
    for y in range(h):
        gy = (y / float(h)) * grid_n
        y0 = int(math.floor(gy)) % grid_n
        y1 = (y0 + 1) % grid_n
        fy = gy - math.floor(gy)
        fy = fy * fy * (3.0 - 2.0 * fy)
        for x in range(w):
            gx = (x / float(w)) * grid_n
            x0 = int(math.floor(gx)) % grid_n
            x1 = (x0 + 1) % grid_n
            fx = gx - math.floor(gx)
            fx = fx * fx * (3.0 - 2.0 * fx)
            v0 = g[y0][x0] * (1.0 - fx) + g[y0][x1] * fx
            v1 = g[y1][x0] * (1.0 - fx) + g[y1][x1] * fx
            out[y * w + x] = v0 * (1.0 - fy) + v1 * fy
    return out


def gen_clean_asphalt_and_sidewalk(size: int = 512):
    n_coarse = make_smooth_noise(size, size, 8, 101)
    n_mid = make_smooth_noise(size, size, 32, 102)
    n_fine = make_smooth_noise(size, size, 128, 103)

    # Smooth weathered Oakland asphalt (no harsh sparkle noise!)
    asp_rgb = bytearray(size * size * 3)
    asp_h = [0.5] * (size * size)
    for i in range(size * size):
        v = n_coarse[i] * 0.45 + n_mid[i] * 0.35 + n_fine[i] * 0.20
        c = 34.0 + v * 26.0
        asp_rgb[i * 3] = clamp_u8(c)
        asp_rgb[i * 3 + 1] = clamp_u8(c + 1.5)
        asp_rgb[i * 3 + 2] = clamp_u8(c + 4.0)
        asp_h[i] = 0.45 + v * 0.12
    write_png_rgb(os.path.join(TEX_DIR, "west_asphalt_albedo.png"), size, size, asp_rgb)
    write_png_rgb(os.path.join(TEX_DIR, "west_asphalt_normal.png"), size, size, height_to_normal(asp_h, size, size, 1.4))

    # Clean weathered concrete sidewalk panels (4x4 slabs with realistic expansion joints & subtle stain)
    sw_rgb = bytearray(size * size * 3)
    sw_h = [0.75] * (size * size)
    panel = size // 2
    for y in range(size):
        py = y % panel
        for x in range(size):
            px = x % panel
            i = y * size + x
            v = n_coarse[i] * 0.55 + n_mid[i] * 0.30 + n_fine[i] * 0.15
            in_seam = (px < 4 or py < 4)
            near_seam = (px < 10 or py < 10 or px > panel - 6 or py > panel - 6)
            if in_seam:
                c = 72.0 + v * 12.0
                sw_h[i] = 0.20
            elif near_seam:
                c = 132.0 + v * 18.0
                sw_h[i] = 0.68
            else:
                c = 148.0 + v * 22.0
                sw_h[i] = 0.78 + v * 0.04
            sw_rgb[i * 3] = clamp_u8(c)
            sw_rgb[i * 3 + 1] = clamp_u8(c - 1.5)
            sw_rgb[i * 3 + 2] = clamp_u8(c - 4.0)
    write_png_rgb(os.path.join(TEX_DIR, "west_sidewalk_albedo.png"), size, size, sw_rgb)
    write_png_rgb(os.path.join(TEX_DIR, "west_sidewalk_normal.png"), size, size, height_to_normal(sw_h, size, size, 1.8))

    # Smooth architectural stucco (subtle plaster variation, zero grain)
    st_rgb = bytearray(size * size * 3)
    st_h = [0.5] * (size * size)
    for i in range(size * size):
        v = n_coarse[i] * 0.55 + n_mid[i] * 0.30 + n_fine[i] * 0.15
        st_rgb[i * 3] = clamp_u8(168.0 + v * 26.0)
        st_rgb[i * 3 + 1] = clamp_u8(154.0 + v * 24.0)
        st_rgb[i * 3 + 2] = clamp_u8(136.0 + v * 22.0)
        st_h[i] = 0.48 + v * 0.08
    write_png_rgb(os.path.join(TEX_DIR, "acorn_stucco_albedo.png"), size, size, st_rgb)
    write_png_rgb(os.path.join(TEX_DIR, "acorn_stucco_normal.png"), size, size, height_to_normal(st_h, size, size, 1.0))


def gen_alpha_leaf_card(size: int = 256):
    """Generates transparent alpha-cutout leafy branch cluster texture for realistic street trees."""
    rng = random.Random(6201)
    rgba = bytearray(size * size * 4)
    # 45 elliptical leaves clustered organically around a central twig
    leaves = []
    for _ in range(52):
        ang = rng.uniform(0, math.tau)
        rad = rng.uniform(0.05, 0.38) * size
        cx = size * 0.5 + math.cos(ang) * rad
        cy = size * 0.5 + math.sin(ang) * rad * 0.92
        la = rng.uniform(0, math.pi)
        rx = rng.uniform(14, 28)
        ry = rng.uniform(8, 16)
        tone = rng.uniform(-18, 24)
        leaves.append((cx, cy, la, rx, ry, tone))

    for y in range(size):
        for x in range(size):
            hit = False
            best_t = 0.0
            best_v = 0.0
            for cx, cy, la, rx, ry, tone in leaves:
                dx = x - cx
                dy = y - cy
                ca = math.cos(la); sa = math.sin(la)
                lx = dx * ca + dy * sa
                ly = -dx * sa + dy * ca
                d = (lx * lx) / (rx * rx) + (ly * ly) / (ry * ry)
                if d <= 1.0:
                    v = 1.0 - d * 0.5
                    if not hit or v > best_v:
                        hit = True
                        best_v = v
                        best_t = tone
            idx = (y * size + x) * 4
            if hit:
                rgba[idx] = clamp_u8(42 + best_v * 32 + best_t * 0.6)
                rgba[idx + 1] = clamp_u8(74 + best_v * 48 + best_t)
                rgba[idx + 2] = clamp_u8(30 + best_v * 18 + best_t * 0.4)
                rgba[idx + 3] = 255
            else:
                rgba[idx] = 35; rgba[idx + 1] = 62; rgba[idx + 2] = 28; rgba[idx + 3] = 0
    write_png_rgba(os.path.join(TEX_DIR, "west_leaf_card_rgba.png"), size, size, rgba)


def gen_palm_frond_rgba(size: int = 256):
    """Generates tapered feathered palm frond alpha-cutout texture."""
    rgba = bytearray(size * size * 4)
    for y in range(size):
        ny = y / float(size) # 0=base, 1=tip
        half_w = math.sin(min(1.0, ny * 1.05) * math.pi) * (size * 0.46)
        for x in range(size):
            dx = abs(x - size * 0.5)
            idx = (y * size + x) * 4
            # Central rachis stem + diagonal feathery leaflets
            in_stem = dx < 4.5 and ny < 0.96
            leaflet_phase = ((y - dx * 0.65) % 12.0) / 12.0
            in_leaf = (dx < half_w) and (leaflet_phase < 0.62) and (ny > 0.04)
            if in_stem:
                rgba[idx] = 66; rgba[idx + 1] = 88; rgba[idx + 2] = 40; rgba[idx + 3] = 255
            elif in_leaf:
                shade = 1.0 - (dx / max(1.0, half_w)) * 0.28
                rgba[idx] = clamp_u8(48 * shade)
                rgba[idx + 1] = clamp_u8(94 * shade)
                rgba[idx + 2] = clamp_u8(34 * shade)
                rgba[idx + 3] = 255
            else:
                rgba[idx] = 40; rgba[idx + 1] = 72; rgba[idx + 2] = 30; rgba[idx + 3] = 0
    write_png_rgba(os.path.join(TEX_DIR, "west_palm_frond_rgba.png"), size, size, rgba)


def fix_adeline_sign():
    """Regenerates ADELINE MARKET & ACORN CAFE signs with proper horizontal padding (zero clipped letters!)."""
    import importlib.util
    spec = importlib.util.spec_from_file_location(
        "cin",
        r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo\tools\generate_west_oakland_cinematic_textures.py",
    )
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    # Render at wider canvas (640x128) so all 14 chars of "ADELINE MARKET" have crisp margin
    mod.gen_storefront_sign("sign_adeline_market.png", "ADELINE MARKET", (255, 215, 95), (255, 160, 30), w=640, h=128)
    mod.gen_storefront_sign("sign_acorn_cafe.png", "ACORN CAFE", (165, 245, 255), (45, 210, 255), w=512, h=128)


# ------------------------------------------------------------------------------
# 2. Parametric Lofted 3D OBJ Mesh Exporters (Real Smooth 3D Models!)
# ------------------------------------------------------------------------------

class ObjBuilder:
    def __init__(self):
        self.verts = []
        self.uvs = []
        self.faces = [] # list of ((v,t), (v,t), (v,t))

    def add_v(self, x, y, z, u=0.0, v=0.0):
        self.verts.append((x, y, z))
        self.uvs.append((u, v))
        return len(self.verts)

    def add_quad(self, a, b, c, d):
        self.faces.append((a, b, c))
        self.faces.append((a, c, d))

    def add_loft(self, rings, closed_u=True, cap_ends=True):
        """Lofts a smooth 3D tube/hull through a sequence of cross-section rings."""
        ring_ids = []
        n_rings = len(rings)
        for ri, ring in enumerate(rings):
            v_coord = ri / float(max(1, n_rings - 1))
            ids = []
            m = len(ring)
            for ci, (x, y, z) in enumerate(ring):
                u_coord = ci / float(max(1, m))
                ids.append(self.add_v(x, y, z, u_coord, v_coord))
            ring_ids.append(ids)

        for ri in range(n_rings - 1):
            r0 = ring_ids[ri]
            r1 = ring_ids[ri + 1]
            m = len(r0)
            limit = m if closed_u else m - 1
            for ci in range(limit):
                c_next = (ci + 1) % m
                self.add_quad(r0[ci], r0[c_next], r1[c_next], r1[ci])

        if cap_ends and closed_u and n_rings >= 2:
            # Start cap
            r0 = ring_ids[0]
            cx = sum(p[0] for p in rings[0]) / len(rings[0])
            cy = sum(p[1] for p in rings[0]) / len(rings[0])
            cz = sum(p[2] for p in rings[0]) / len(rings[0])
            c0 = self.add_v(cx, cy, cz, 0.5, 0.5)
            for ci in range(len(r0)):
                self.faces.append((c0, r0[(ci + 1) % len(r0)], r0[ci]))
            # End cap
            rn = ring_ids[-1]
            cx = sum(p[0] for p in rings[-1]) / len(rings[-1])
            cy = sum(p[1] for p in rings[-1]) / len(rings[-1])
            cz = sum(p[2] for p in rings[-1]) / len(rings[-1])
            cn = self.add_v(cx, cy, cz, 0.5, 0.5)
            for ci in range(len(rn)):
                self.faces.append((cn, rn[ci], rn[(ci + 1) % len(rn)]))

    def add_cylinder(self, cx, cy, cz, rx, ry, length, axis='x', segs=16):
        rings = []
        for s in (-0.5, -0.42, 0.42, 0.5):
            r_scale = 0.86 if abs(s) > 0.45 else 1.0
            ring = []
            for i in range(segs):
                a = (i / float(segs)) * math.tau
                ca, sa = math.cos(a) * r_scale, math.sin(a) * r_scale
                if axis == 'x':
                    ring.append((cx + s * length, cy + ca * ry, cz + sa * rx))
                elif axis == 'y':
                    ring.append((cx + ca * rx, cy + s * length, cz + sa * ry))
                else:
                    ring.append((cx + ca * rx, cy + sa * ry, cz + s * length))
            rings.append(ring)
        self.add_loft(rings, closed_u=True, cap_ends=True)

    def save(self, path: str):
        with open(path, "w", encoding="utf-8") as f:
            f.write("# Procedural Sculpted 3D Asset for THE UNDERWORLD\n")
            for x, y, z in self.verts:
                f.write(f"v {x:.4f} {y:.4f} {z:.4f}\n")
            for u, v in self.uvs:
                f.write(f"vt {u:.4f} {v:.4f}\n")
            for a, b, c in self.faces:
                f.write(f"f {a}/{a} {b}/{b} {c}/{c}\n")


def export_hero_coupe():
    """Exports a sleek, sculpted modern street coupe (inspired by classic-modern black coupe in reference)."""
    body = ObjBuilder()
    # Loft 14 smooth longitudinal cross-sections from rear bumper (-2.30m) to front bumper (+2.30m)
    # Profile: (z, half_w_bot, half_w_belt, half_w_top, y_bot, y_belt, y_top)
    stations = [
        (-2.30, 0.84, 0.88, 0.82, 0.30, 0.72, 0.86), # Rear bumper
        (-2.18, 0.88, 0.93, 0.86, 0.26, 0.78, 0.92), # Rear trunk tail
        (-1.60, 0.91, 0.95, 0.88, 0.24, 0.82, 0.95), # Trunk deck
        (-1.22, 0.92, 0.95, 0.76, 0.24, 0.84, 1.32), # Rear glass / C-pillar base
        (-0.85, 0.92, 0.94, 0.70, 0.24, 0.86, 1.40), # Rear roof
        ( 0.05, 0.92, 0.94, 0.70, 0.24, 0.86, 1.41), # Center roof
        ( 0.55, 0.92, 0.94, 0.72, 0.24, 0.86, 1.36), # Windshield header
        ( 1.02, 0.92, 0.95, 0.86, 0.24, 0.84, 0.94), # Base of windshield / cowl
        ( 1.68, 0.90, 0.94, 0.85, 0.25, 0.80, 0.90), # Mid hood
        ( 2.15, 0.86, 0.90, 0.80, 0.27, 0.74, 0.83), # Front nose
        ( 2.30, 0.80, 0.84, 0.76, 0.31, 0.66, 0.74), # Front grille/bumper
    ]
    rings = []
    for z, wb, wm, wt, yb, ym, yt in stations:
        # 10-point smooth rounded cross-section
        ring = [
            (-wb * 0.85, yb, z),
            ( wb * 0.85, yb, z),
            ( wm,        yb + (ym - yb) * 0.45, z),
            ( wm,        ym, z),
            ( wt * 1.02, ym + (yt - ym) * 0.55, z),
            ( wt * 0.80, yt, z),
            (-wt * 0.80, yt, z),
            (-wt * 1.02, ym + (yt - ym) * 0.55, z),
            (-wm,        ym, z),
            (-wm,        yb + (ym - yb) * 0.45, z),
        ]
        rings.append(ring)
    body.add_loft(rings, closed_u=True, cap_ends=True)
    body.save(os.path.join(MOD_DIR, "sedan_hero_body.obj"))

    # Separate wheels & dark cabin greenhouse glass
    wheels = ObjBuilder()
    for sx in (-0.88, 0.88):
        for sz in (-1.38, 1.42):
            wheels.add_cylinder(sx, 0.34, sz, 0.34, 0.34, 0.25, axis='x', segs=16)
    wheels.save(os.path.join(MOD_DIR, "sedan_hero_wheels.obj"))

    glass = ObjBuilder()
    g_stations = [
        (-1.16, 0.78, 0.86, 1.30),
        (-0.82, 0.73, 0.88, 1.38),
        ( 0.05, 0.73, 0.88, 1.39),
        ( 0.52, 0.75, 0.88, 1.34),
        ( 0.96, 0.82, 0.86, 0.96),
    ]
    g_rings = []
    for z, w, yb, yt in g_stations:
        g_rings.append([(-w, yb, z), (w, yb, z), (w * 0.92, yt, z), (-w * 0.92, yt, z)])
    glass.add_loft(g_rings, closed_u=True, cap_ends=True)
    glass.save(os.path.join(MOD_DIR, "sedan_hero_glass.obj"))


def export_hero_human():
    """Exports an anatomically proportioned 1.78m 3D human streetwear character (jacket + pants + head)."""
    jacket = ObjBuilder()
    # Sculpted upper torso + streetwear jacket (y = 0.86 to 1.48)
    t_stations = [
        (0.86, 0.21, 0.14), # Jacket waist hem
        (1.02, 0.20, 0.13), # Mid waist
        (1.22, 0.24, 0.15), # Chest
        (1.38, 0.27, 0.14), # Broad shoulders
        (1.45, 0.18, 0.11), # Collar base
        (1.50, 0.08, 0.08), # Collar top
    ]
    rings = []
    for y, rx, rz in t_stations:
        rings.append([(math.cos(i / 12.0 * math.tau) * rx, y, math.sin(i / 12.0 * math.tau) * rz) for i in range(12)])
    jacket.add_loft(rings)
    # Sculpted left & right jacket sleeves / arms with slight natural bend
    for sx in (-1.0, 1.0):
        arm_rings = []
        pts = [
            (sx * 0.24, 1.37, 0.00, 0.075),
            (sx * 0.29, 1.24, -0.01, 0.068),
            (sx * 0.30, 1.08, 0.02, 0.060),
            (sx * 0.29, 0.92, 0.05, 0.052),
            (sx * 0.28, 0.82, 0.06, 0.044),
        ]
        for ax, ay, az, ar in pts:
            arm_rings.append([(ax + math.cos(i / 10.0 * math.tau) * ar, ay, az + math.sin(i / 10.0 * math.tau) * ar) for i in range(10)])
        jacket.add_loft(arm_rings)
    jacket.save(os.path.join(MOD_DIR, "player_hero_jacket.obj"))

    pants = ObjBuilder()
    # Hips + left/right cargo-pant legs + sneakers (y = 0.0 to 0.90)
    for sx in (-0.105, 0.105):
        leg_rings = []
        pts = [
            (sx, 0.90, 0.00, 0.095, 0.105), # Hip
            (sx, 0.68, 0.01, 0.085, 0.090), # Thigh
            (sx, 0.46, 0.02, 0.072, 0.078), # Knee
            (sx, 0.22, 0.00, 0.064, 0.068), # Calf
            (sx, 0.08, 0.01, 0.056, 0.075), # Ankle
            (sx, 0.00, 0.04, 0.062, 0.135), # Sneaker sole
        ]
        for lx, ly, lz, rx, rz in pts:
            leg_rings.append([(lx + math.cos(i / 10.0 * math.tau) * rx, ly, lz + math.sin(i / 10.0 * math.tau) * rz) for i in range(10)])
        pants.add_loft(leg_rings)
    pants.save(os.path.join(MOD_DIR, "player_hero_pants.obj"))

    head = ObjBuilder()
    h_stations = [
        (1.48, 0.062, 0.062), # Neck
        (1.56, 0.078, 0.088), # Jaw
        (1.64, 0.096, 0.108), # Cheek/ears
        (1.72, 0.095, 0.106), # Forehead
        (1.78, 0.055, 0.065), # Crown
    ]
    h_rings = []
    for y, rx, rz in h_stations:
        h_rings.append([(math.cos(i / 12.0 * math.tau) * rx, y, math.sin(i / 12.0 * math.tau) * rz) for i in range(12)])
    head.add_loft(h_rings)
    head.save(os.path.join(MOD_DIR, "player_hero_head.obj"))


def export_hero_trees():
    """Exports branching street tree + alpha-card leafy canopy AND curved palm + arched feathered fronds."""
    # 1. Branching street tree trunk
    trunk = ObjBuilder()
    t_pts = [(0.0, 0.0, 0.0, 0.24), (0.04, 1.2, 0.02, 0.18), (0.06, 2.5, -0.02, 0.14), (0.02, 3.6, 0.0, 0.10)]
    t_rings = [[(x + math.cos(i / 8.0 * math.tau) * r, y, z + math.sin(i / 8.0 * math.tau) * r) for i in range(8)] for x, y, z, r in t_pts]
    trunk.add_loft(t_rings)
    for ang_deg in (20, 110, 210, 300):
        ang = math.radians(ang_deg)
        dx, dz = math.cos(ang), math.sin(ang)
        b_pts = [(0.02, 2.8, 0.0, 0.09), (dx * 0.9, 3.8, dz * 0.9, 0.06), (dx * 1.7, 4.7, dz * 1.7, 0.03)]
        b_rings = [[(x + math.cos(i / 6.0 * math.tau) * r, y, z + math.sin(i / 6.0 * math.tau) * r) for i in range(6)] for x, y, z, r in b_pts]
        trunk.add_loft(b_rings)
    trunk.save(os.path.join(MOD_DIR, "tree_hero_trunk.obj"))

    # 2. Crossed alpha-cutout leafy branch cards (14 double-sided foliage cards per tree!)
    canopy = ObjBuilder()
    rng = random.Random(7100)
    for ci in range(16):
        ang = (ci / 16.0) * math.tau + rng.uniform(-0.2, 0.2)
        rad = rng.uniform(0.3, 1.9)
        cx = math.cos(ang) * rad
        cz = math.sin(ang) * rad
        cy = 4.6 + rng.uniform(-0.85, 1.35)
        sz = rng.uniform(1.6, 2.4) * 0.5
        yaw = rng.uniform(0, math.tau)
        pitch = rng.uniform(-0.45, 0.45)
        ca, sa = math.cos(yaw), math.sin(yaw)
        cp, sp = math.cos(pitch), math.sin(pitch)
        # Emit two crossed quads per leaf cluster
        for rot_off in (0.0, math.pi * 0.5):
            cy2, sy2 = math.cos(yaw + rot_off), math.sin(yaw + rot_off)
            rx_v = (cy2 * sz, 0.0, sy2 * sz)
            ry_v = (-sy2 * sp * sz, cp * sz, cy2 * sp * sz)
            v0 = canopy.add_v(cx - rx_v[0] - ry_v[0], cy - ry_v[1], cz - rx_v[2] - ry_v[2], 0.0, 1.0)
            v1 = canopy.add_v(cx + rx_v[0] - ry_v[0], cy - ry_v[1], cz + rx_v[2] - ry_v[2], 1.0, 1.0)
            v2 = canopy.add_v(cx + rx_v[0] + ry_v[0], cy + ry_v[1], cz + rx_v[2] + ry_v[2], 1.0, 0.0)
            v3 = canopy.add_v(cx - rx_v[0] + ry_v[0], cy + ry_v[1], cz - rx_v[2] + ry_v[2], 0.0, 0.0)
            canopy.add_quad(v0, v1, v2, v3)
    canopy.save(os.path.join(MOD_DIR, "tree_hero_canopy.obj"))

    # 3. Gracefully arched California Palm fronds (12 curved segmented alpha-cutout fronds!)
    fronds = ObjBuilder()
    for fi in range(12):
        ang = (fi / 12.0) * math.tau + (0.15 if fi % 2 else 0.0)
        ca, sa = math.cos(ang), math.sin(ang)
        elev_bias = 0.55 if (fi % 2 == 0) else 0.15
        # 5-segment gracefully drooping arch
        segs = 5
        flen = 3.6
        w_half = 0.72
        prev_l = prev_r = None
        for si in range(segs + 1):
            t = si / float(segs)
            r = t * flen
            y = elev_bias * math.sin(t * math.pi * 0.72) * 1.4 - (t * t) * 1.35
            x = ca * r
            z = sa * r
            px = -sa * w_half
            pz = ca * w_half
            vl = fronds.add_v(x - px, y, z - pz, 0.0, t)
            vr = fronds.add_v(x + px, y, z + pz, 1.0, t)
            if prev_l is not None:
                fronds.add_quad(prev_l, prev_r, vr, vl)
            prev_l, prev_r = vl, vr
    fronds.save(os.path.join(MOD_DIR, "palm_hero_fronds.obj"))


if __name__ == "__main__":
    gen_clean_asphalt_and_sidewalk(512)
    gen_alpha_leaf_card(256)
    gen_palm_frond_rgba(256)
    fix_adeline_sign()
    export_hero_coupe()
    export_hero_human()
    export_hero_trees()
    print("HERO_3D_ASSETS_AND_TEXTURES_GENERATED_OK")
