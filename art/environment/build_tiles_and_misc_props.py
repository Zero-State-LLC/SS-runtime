#!/usr/bin/env python3
"""Generate D-133 weathered SF daylight ground tiles (7) & flat/decal props (4) strictly inside BP-011 L=64-106, C<=17."""
from __future__ import annotations

from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

REPO_ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = REPO_ROOT / "art" / "environment" / "candidates"


def tileable_noise(w: int, h: int, seed: int, scale: int = 8) -> np.ndarray:
    rng = np.random.default_rng(seed)
    small = rng.uniform(0.0, 1.0, (max(2, h // scale), max(2, w // scale))).astype(np.float32)
    # Periodic wrap-pad before bilinear resize so tile seams are 100% seamless
    padded = np.pad(small, 1, mode="wrap")
    im = Image.fromarray((padded * 255).astype(np.uint8), "L").resize((w + 2 * scale, h + 2 * scale), Image.Resampling.BILINEAR)
    arr = np.asarray(im, dtype=np.float32)[scale : scale + h, scale : scale + w] / 255.0
    return arr


def multi_octave_tile(w: int, h: int, seed: int) -> np.ndarray:
    n1 = tileable_noise(w, h, seed, 32)
    n2 = tileable_noise(w, h, seed + 17, 12)
    n3 = tileable_noise(w, h, seed + 53, 4)
    return 0.50 * n1 + 0.32 * n2 + 0.18 * n3


def save_tile(name: str, rgb: np.ndarray) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    im = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    im.save(OUT_DIR / f"{name}@4x.png", optimize=True)


def build_ground_tiles() -> None:
    w = h = 256
    # 1. env_ground_asphalt: weathered daylight SF asphalt with aggregate speckle & faint crack seams
    n = multi_octave_tile(w, h, 101)
    fine = tileable_noise(w, h, 102, 2)
    base = np.zeros((h, w, 3), dtype=np.float32)
    base[..., 0] = 66 + (n - 0.5) * 18 + (fine - 0.5) * 10
    base[..., 1] = 70 + (n - 0.5) * 18 + (fine - 0.5) * 10
    base[..., 2] = 78 + (n - 0.5) * 18 + (fine - 0.5) * 10
    im = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), "RGB")
    dr = ImageDraw.Draw(im)
    dr.line([(18, 0), (42, 74), (36, 152), (55, 255)], fill=(48, 51, 57), width=2)
    dr.line([(140, 0), (162, 118), (150, 255)], fill=(52, 55, 62), width=1)
    save_tile("env_ground_asphalt", np.asarray(im, dtype=np.float32))

    # 2. env_ground_sidewalk: classic SF concrete sidewalk slabs (2x2 scored squares, subtle gum/weather mottling)
    n = multi_octave_tile(w, h, 201)
    fine = tileable_noise(w, h, 202, 3)
    base = np.zeros((h, w, 3), dtype=np.float32)
    base[..., 0] = 128 + (n - 0.5) * 20 + (fine - 0.5) * 8
    base[..., 1] = 128 + (n - 0.5) * 20 + (fine - 0.5) * 8
    base[..., 2] = 126 + (n - 0.5) * 18 + (fine - 0.5) * 8
    im = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), "RGB")
    dr = ImageDraw.Draw(im)
    for pos in (0, 128):
        dr.line([(pos, 0), (pos, h)], fill=(86, 86, 84), width=3)
        dr.line([(pos + 2, 0), (pos + 2, h)], fill=(144, 144, 140), width=1)
        dr.line([(0, pos), (w, pos)], fill=(86, 86, 84), width=3)
        dr.line([(0, pos + 2), (w, pos + 2)], fill=(144, 144, 140), width=1)
    save_tile("env_ground_sidewalk", np.asarray(im, dtype=np.float32))

    # 3. env_ground_plaza: SF civic ashlar granite pavers (staggered running bond)
    n = multi_octave_tile(w, h, 301)
    base = np.zeros((h, w, 3), dtype=np.float32)
    base[..., 0] = 142 + (n - 0.5) * 18
    base[..., 1] = 140 + (n - 0.5) * 18
    base[..., 2] = 135 + (n - 0.5) * 16
    im = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), "RGB")
    dr = ImageDraw.Draw(im)
    row_h = 32
    for r in range(0, h, row_h):
        dr.line([(0, r), (w, r)], fill=(96, 94, 90), width=2)
        offset = 32 if (r // row_h) % 2 else 0
        for c in range(offset, w, 64):
            dr.line([(c, r), (c, r + row_h)], fill=(96, 94, 90), width=2)
    save_tile("env_ground_plaza", np.asarray(im, dtype=np.float32))

    # 4. env_ground_service: weathered dark concrete loading yard with subtle oil patina
    n = multi_octave_tile(w, h, 401)
    base = np.zeros((h, w, 3), dtype=np.float32)
    base[..., 0] = 88 + (n - 0.5) * 20
    base[..., 1] = 90 + (n - 0.5) * 20
    base[..., 2] = 92 + (n - 0.5) * 18
    im = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), "RGB")
    dr = ImageDraw.Draw(im)
    dr.line([(128, 0), (128, h)], fill=(62, 64, 66), width=3)
    dr.line([(0, 128), (w, 128)], fill=(62, 64, 66), width=3)
    save_tile("env_ground_service", np.asarray(im, dtype=np.float32))

    # 5. env_ground_steps: SF civic granite steps with dark riser shadow & pale tread nosing
    n = multi_octave_tile(w, h, 501)
    base = np.zeros((h, w, 3), dtype=np.float32)
    base[..., 0] = 136 + (n - 0.5) * 16
    base[..., 1] = 135 + (n - 0.5) * 16
    base[..., 2] = 132 + (n - 0.5) * 16
    im = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), "RGB")
    dr = ImageDraw.Draw(im)
    for y in range(0, h, 32):
        dr.rectangle([0, y, w, y + 4], fill=(156, 154, 149))
        dr.rectangle([0, y + 26, w, y + 31], fill=(82, 82, 80))
    save_tile("env_ground_steps", np.asarray(im, dtype=np.float32))

    # 6. env_ground_railbed: SF historic basalt cobblestone railbed
    n = multi_octave_tile(w, h, 601)
    base = np.zeros((h, w, 3), dtype=np.float32)
    base[..., 0] = 74 + (n - 0.5) * 22
    base[..., 1] = 76 + (n - 0.5) * 22
    base[..., 2] = 82 + (n - 0.5) * 22
    im = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), "RGB")
    dr = ImageDraw.Draw(im)
    for r in range(0, h, 16):
        dr.line([(0, r), (w, r)], fill=(46, 48, 52), width=2)
        off = 16 if (r // 16) % 2 else 0
        for c in range(off, w, 32):
            dr.line([(c, r), (c, r + 16)], fill=(46, 48, 52), width=2)
    save_tile("env_ground_railbed", np.asarray(im, dtype=np.float32))

    # 7. env_ground_exterior_skirt: deep muted urban slate perimeter
    n = multi_octave_tile(w, h, 701)
    base = np.zeros((h, w, 3), dtype=np.float32)
    base[..., 0] = 52 + (n - 0.5) * 12
    base[..., 1] = 55 + (n - 0.5) * 12
    base[..., 2] = 61 + (n - 0.5) * 12
    save_tile("env_ground_exterior_skirt", base)


def build_flat_props() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    # 1. env_prop_utility_covers (256x256 @4x): ornate SF cast-iron manhole cover with radial diamond tread
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    dr.ellipse([14, 14, 242, 242], fill=(42, 44, 48, 255), outline=(24, 24, 26, 255), width=5)
    dr.ellipse([26, 26, 230, 230], fill=(64, 66, 70, 255), outline=(36, 38, 42, 255), width=4)
    dr.ellipse([44, 44, 212, 212], fill=(56, 58, 62, 255), outline=(78, 80, 84, 255), width=2)
    for r in (62, 92, 122, 152, 182):
        for c in (62, 92, 122, 152, 182):
            if (r - 128) ** 2 + (c - 128) ** 2 < 78 ** 2:
                dr.rectangle([c - 4, r - 4, c + 4, r + 4], fill=(82, 84, 88, 255), outline=(38, 40, 44, 255))
    dr.ellipse([110, 110, 146, 146], fill=(52, 54, 58, 255), outline=(88, 86, 80, 255), width=3)
    im.save(OUT_DIR / "env_prop_utility_covers@4x.png", optimize=True)

    # 2. env_prop_vent_grate (384x256 @4x): recessed subway/Muni cast-iron ventilation grate
    im = Image.new("RGBA", (384, 256), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    dr.rectangle([10, 14, 374, 242], fill=(44, 46, 50, 255), outline=(24, 24, 26, 255), width=5)
    dr.rectangle([22, 26, 362, 230], fill=(28, 30, 34, 255), outline=(78, 80, 84, 255), width=3)
    for x in range(34, 356, 16):
        dr.rectangle([x, 30, x + 7, 226], fill=(74, 77, 82, 255), outline=(38, 40, 44, 255))
    dr.rectangle([22, 122, 362, 134], fill=(64, 67, 72, 255), outline=(34, 36, 40, 255))
    im.save(OUT_DIR / "env_prop_vent_grate@4x.png", optimize=True)

    # 3. env_prop_barricade (512x192 @4x): weathered SF civic sawhorse barricade with ochre-black hazard stripes
    im = Image.new("RGBA", (512, 192), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    # A-frame dark steel legs
    for lx in (64, 412):
        dr.rectangle([lx, 24, lx + 28, 178], fill=(54, 56, 60, 255), outline=(24, 24, 26, 255), width=4)
    # Top hazard plank (clip stripes cleanly inside [20, 492])
    plank = Image.new("RGBA", (472, 74), (186, 146, 56, 255))
    pdr = ImageDraw.Draw(plank)
    for sx in range(-60, 500, 48):
        pdr.polygon([(sx, 74), (sx + 22, 74), (sx + 48, 0), (sx + 26, 0)], fill=(40, 42, 46, 255))
    im.alpha_composite(plank, (20, 36))
    dr.rectangle([20, 36, 492, 110], outline=(26, 26, 28, 255), width=5)
    # Lower cross-plank
    dr.rectangle([42, 126, 470, 152], fill=(142, 140, 134, 255), outline=(28, 28, 30, 255), width=4)
    im.save(OUT_DIR / "env_prop_barricade@4x.png", optimize=True)

    # 4. env_prop_rail_strip (1024x256 @2x): flush embedded SF Muni steel streetcar rail strip with basalt cobble channel
    im = Image.new("RGBA", (1024, 256), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    dr.rectangle([0, 68, 1024, 188], fill=(74, 76, 82, 255))
    for x in range(0, 1024, 32):
        dr.line([(x, 68), (x, 188)], fill=(52, 54, 58, 255), width=2)
    for ry in (84, 162):
        dr.rectangle([0, ry - 4, 1024, ry + 10], fill=(38, 40, 44, 255))
        dr.rectangle([0, ry, 1024, ry + 5], fill=(154, 158, 164, 255))
    im.save(OUT_DIR / "env_prop_rail_strip@2x.png", optimize=True)


if __name__ == "__main__":
    build_ground_tiles()
    build_flat_props()
    print("Generated 7 weathered ground tiles + 4 flat/decal props.")
