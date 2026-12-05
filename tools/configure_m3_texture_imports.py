import glob
import os


def configure_imports(tex_dir: str) -> int:
    count = 0
    for imp_path in sorted(glob.glob(os.path.join(tex_dir, "*.png.import"))):
        base = os.path.basename(imp_path).lower()
        is_normal = "_normal." in base
        with open(imp_path, "r", encoding="utf-8") as f:
            lines = f.read().splitlines()

        out_lines = []
        for line in lines:
            if line.startswith("compress/mode="):
                out_lines.append("compress/mode=2")
            elif line.startswith("compress/normal_map="):
                out_lines.append("compress/normal_map=1" if is_normal else "compress/normal_map=0")
            elif line.startswith("mipmaps/generate="):
                out_lines.append("mipmaps/generate=true")
            elif line.startswith("detect_3d/compress_to="):
                out_lines.append("detect_3d/compress_to=1")
            elif line.startswith('"vram_texture":'):
                out_lines.append('"vram_texture": true')
            else:
                out_lines.append(line)

        with open(imp_path, "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(out_lines) + "\n")
        count += 1
    return count


if __name__ == "__main__":
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    tdir = os.path.join(root, "assets", "textures", "oakland_m3")
    n = configure_imports(tdir)
    print(f"Configured {n} M3 .png.import files for VRAM compression + mipmaps")
