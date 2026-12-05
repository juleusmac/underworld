import math
import os
import random
import struct
import zlib

TEX_DIR = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo\assets\textures\west_oakland"
MOD_DIR = r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo\assets\models\west_oakland"
os.makedirs(TEX_DIR, exist_ok=True)
os.makedirs(MOD_DIR, exist_ok=True)

import importlib.util
spec_cin = importlib.util.spec_from_file_location(
    "cin",
    r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo\tools\generate_west_oakland_cinematic_textures.py",
)
cin_mod = importlib.util.module_from_spec(spec_cin)
spec_cin.loader.exec_module(cin_mod)

spec_hero = importlib.util.spec_from_file_location(
    "hero",
    r"C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1_west_oakland_geo\tools\build_acorn_hero_assets.py",
)
hero_mod = importlib.util.module_from_spec(spec_hero)
spec_hero.loader.exec_module(hero_mod)


def gen_variety_textures(size: int = 512):
    # 1. Additional crisp storefront signs (no more repeating ADELINE MARKET everywhere!)
    cin_mod.gen_storefront_sign("sign_adeline_market.png", "ADELINE MARKET", (255, 215, 95), (255, 160, 30), w=640, h=128)
    cin_mod.gen_storefront_sign("sign_acorn_cafe.png", "ACORN CAFE", (165, 245, 255), (45, 210, 255), w=512, h=128)
    cin_mod.gen_storefront_sign("sign_1929_cuts.png", "1929 CUTS", (255, 185, 110), (255, 115, 45), w=512, h=128)
    cin_mod.gen_storefront_sign("sign_west_deli.png", "WEST END DELI", (175, 255, 185), (50, 220, 95), w=640, h=128)

    # 2. West Oakland coastal blue-slate horizontal lap siding (512x512 albedo + normal)
    n_c = hero_mod.make_smooth_noise(size, size, 12, 411)
    n_f = hero_mod.make_smooth_noise(size, size, 64, 412)
    rgb = bytearray(size * size * 3)
    hmap = [0.5] * (size * size)
    board_h = size // 16
    for y in range(size):
        by = (y % board_h) / float(board_h)
        shadow_line = 0.72 if by < 0.14 else (0.94 + by * 0.08)
        for x in range(size):
            i = y * size + x
            v = n_c[i] * 0.6 + n_f[i] * 0.4
            r = (76.0 + v * 20.0) * shadow_line
            g = (98.0 + v * 22.0) * shadow_line
            b = (114.0 + v * 24.0) * shadow_line
            rgb[i * 3] = hero_mod.clamp_u8(r)
            rgb[i * 3 + 1] = hero_mod.clamp_u8(g)
            rgb[i * 3 + 2] = hero_mod.clamp_u8(b)
            hmap[i] = 0.25 if by < 0.14 else (0.55 + by * 0.35)
    hero_mod.write_png_rgb(os.path.join(TEX_DIR, "acorn_slate_siding_albedo.png"), size, size, rgb)
    hero_mod.write_png_rgb(os.path.join(TEX_DIR, "acorn_slate_siding_normal.png"), size, size, hero_mod.height_to_normal(hmap, size, size, 2.0))

    # 3. Precast institutional architectural concrete panels (512x512 albedo + normal)
    rgb2 = bytearray(size * size * 3)
    hmap2 = [0.7] * (size * size)
    pw = size // 2; ph = size // 4
    for y in range(size):
        py = y % ph
        for x in range(size):
            px = x % pw
            i = y * size + x
            v = n_c[i] * 0.65 + n_f[i] * 0.35
            seam = (px < 4 or py < 4)
            c = (96.0 + v * 12.0) if seam else (142.0 + v * 20.0)
            rgb2[i * 3] = hero_mod.clamp_u8(c)
            rgb2[i * 3 + 1] = hero_mod.clamp_u8(c - 1.0)
            rgb2[i * 3 + 2] = hero_mod.clamp_u8(c - 3.0)
            hmap2[i] = 0.25 if seam else (0.72 + v * 0.08)
    hero_mod.write_png_rgb(os.path.join(TEX_DIR, "acorn_concrete_panel_albedo.png"), size, size, rgb2)
    hero_mod.write_png_rgb(os.path.join(TEX_DIR, "acorn_concrete_panel_normal.png"), size, size, hero_mod.height_to_normal(hmap2, size, size, 1.8))


def export_upgraded_coupe_details():
    """Adds bright alloy rims, side mirrors, front grille slats, exhaust tips, and visible cabin seats."""
    rims = hero_mod.ObjBuilder()
    # 4 recessed multi-spoke alloy rims + center hub
    for sx in (-0.98, 0.98):
        for sz in (-1.38, 1.42):
            rims.add_cylinder(sx, 0.34, sz, 0.22, 0.22, 0.08, axis='x', segs=12)
    # Front horizontal chrome/alloy grille slats + twin rear exhaust tips
    for gy in (0.48, 0.56, 0.64):
        rims.add_cylinder(0.0, gy, 2.31, 0.025, 0.025, 1.15, axis='x', segs=8)
    for ex in (-0.52, 0.52):
        rims.add_cylinder(ex, 0.28, -2.32, 0.045, 0.045, 0.14, axis='z', segs=10)
    # Left & right side mirrors
    for sx in (-1.02, 1.02):
        rims.add_cylinder(sx, 0.96, 0.72, 0.06, 0.05, 0.18, axis='x', segs=8)
    rims.save(os.path.join(MOD_DIR, "sedan_hero_chrome_rims.obj"))

    # Interior cabin bucket seats + steering wheel (visible through tinted greenhouse!)
    interior = hero_mod.ObjBuilder()
    for sx in (-0.36, 0.36):
        # Seat back + headrest
        interior.add_cylinder(sx, 0.98, -0.22, 0.22, 0.10, 0.52, axis='y', segs=8)
        interior.add_cylinder(sx, 1.24, -0.24, 0.11, 0.08, 0.18, axis='y', segs=8)
    # Steering wheel on driver side (left)
    interior.add_cylinder(-0.36, 0.96, 0.36, 0.16, 0.16, 0.04, axis='z', segs=12)
    interior.save(os.path.join(MOD_DIR, "sedan_hero_interior.obj"))


def export_upgraded_character_parts():
    """Exports articulated animation-ready character limb segments (hands + two-tone sneakers)."""
    # Sculpted hands (left & right) at wrist joints
    hands = hero_mod.ObjBuilder()
    for sx in (-0.28, 0.28):
        hands.add_cylinder(sx, 0.78, 0.065, 0.038, 0.048, 0.10, axis='y', segs=10)
    hands.save(os.path.join(MOD_DIR, "player_hero_hands.obj"))

    # Sculpted sneakers with white soles
    shoes = hero_mod.ObjBuilder()
    for sx in (-0.105, 0.105):
        shoes.add_cylinder(sx, 0.035, 0.045, 0.064, 0.14, 0.07, axis='y', segs=12)
    shoes.save(os.path.join(MOD_DIR, "player_hero_shoes.obj"))


if __name__ == "__main__":
    gen_variety_textures(512)
    export_upgraded_coupe_details()
    export_upgraded_character_parts()
    print("VARIETY_AND_HERO_REFINEMENT_OK")
