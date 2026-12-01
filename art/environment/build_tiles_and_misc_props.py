#!/usr/bin/env python3
"""Generate D-133 / OD-3 weathered SF daylight ground tiles (7) & ground-plane decals (3) strictly inside BP-011 L=64-106, C<=17.

Note: `env_prop_barricade` is now a full 3D Blender 4.2.5 LTS upright render in `render_all_props.py` (OD-3).
"""
from __future__ import annotations

from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

REPO_ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = REPO_ROOT / "art" / "environment" / "candidates"


def tileable_noise(w: int, h: int, seed: int, scale: int = 8) -> np.ndarray:
    rng = np.random.default_rng(seed)
    small = rng.uniform(0.0, 1.0, (max(2, h // scale), max(2, w // scale))).astype(np.float32)
    padded = np.pad(small, 1, mode="wrap")
    im = Image.fromarray((padded * 255).astype(np.uint8), "L").resize(
        (w + 2 * scale, h + 2 * scale), Image.Resampling.BILINEAR
    )
    arr = np.asarray(im, dtype=np.float32)[scale : scale + h, scale : scale + w] / 255.0
    return arr


def multi_octave_tile(w: int, h: int, seed: int) -> np.ndarray:
    n1 = tileable_noise(w, h, seed, 32)
    n2 = tileable_noise(w, h, seed + 17, 12)
    n3 = tileable_noise(w, h, seed + 53, 4)
    return 0.50 * n1 + 0.32 * n2 + 0.18 * n3


def apply_weathering_rgba(im: Image.Image, seed: int, amp: float = 16.0, rust_tint: float = 0.0) -> Image.Image:
    w, h = im.size
    arr = np.asarray(im, dtype=np.float32)
    n = multi_octave_tile(w, h, seed) - 0.5
    fine = tileable_noise(w, h, seed + 99, 2) - 0.5
    delta = n * amp + fine * (amp * 0.45)
    mask = (arr[..., 3] > 20).astype(np.float32)
    for c in range(3):
        arr[..., c] = np.clip(arr[..., c] + delta * mask, 0, 255)
    if rust_tint > 0:
        rust = np.clip((n + 0.15) * 2.2, 0.0, 1.0) * rust_tint * mask
        arr[..., 0] = np.clip(arr[..., 0] * (1 - rust) + 92.0 * rust, 0, 255)
        arr[..., 1] = np.clip(arr[..., 1] * (1 - rust) + 64.0 * rust, 0, 255)
        arr[..., 2] = np.clip(arr[..., 2] * (1 - rust) + 46.0 * rust, 0, 255)
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def save_tile(name: str, rgb: np.ndarray) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    im = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    im.save(OUT_DIR / f"{name}@4x.png", optimize=True)


def build_ground_tiles() -> None:
    w = h = 256
    # 1. env_ground_asphalt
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

    # 2. env_ground_sidewalk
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

    # 3. env_ground_plaza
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

    # 4. env_ground_service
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

    # 5. env_ground_steps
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

    # 6. env_ground_railbed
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

    # 7. env_ground_exterior_skirt
    n = multi_octave_tile(w, h, 701)
    base = np.zeros((h, w, 3), dtype=np.float32)
    base[..., 0] = 52 + (n - 0.5) * 12
    base[..., 1] = 55 + (n - 0.5) * 12
    base[..., 2] = 61 + (n - 0.5) * 12
    save_tile("env_ground_exterior_skirt", base)


def build_ground_plane_decals() -> None:
    """Weathered SF ground-plane ironwork decals (explicitly ground-plane, never upright)."""
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    # 1. env_prop_utility_covers (256x256 @4x): weathered SF cast-iron manhole cover
    # with recessed pavement collar, beveled rim, radial bolt lugs, and diamond tread.
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    # Recessed asphalt shadow collar
    dr.ellipse([12, 12, 244, 244], fill=(32, 34, 38, 220))
    # Outer cast-iron collar + top-left daylight rim highlight
    dr.ellipse([18, 18, 238, 238], fill=(54, 56, 60, 255), outline=(22, 23, 25, 255), width=5)
    dr.arc([22, 22, 234, 234], start=195, end=330, fill=(104, 106, 110, 255), width=3)
    dr.arc([22, 22, 234, 234], start=15, end=155, fill=(28, 30, 34, 255), width=3)
    # Recessed lid ring
    dr.ellipse([34, 34, 222, 222], fill=(68, 70, 74, 255), outline=(30, 32, 36, 255), width=4)
    dr.ellipse([48, 48, 208, 208], fill=(58, 60, 64, 255), outline=(88, 90, 94, 255), width=2)
    # Radial ribs + diamond grip studs with directional shading
    for ang_deg in range(0, 360, 30):
        ang = np.deg2rad(ang_deg)
        x1, y1 = 128 + int(28 * np.cos(ang)), 128 + int(28 * np.sin(ang))
        x2, y2 = 128 + int(78 * np.cos(ang)), 128 + int(78 * np.sin(ang))
        dr.line([(x1, y1), (x2, y2)], fill=(42, 44, 48, 255), width=3)
        dr.line([(x1 - 1, y1 - 1), (x2 - 1, y2 - 1)], fill=(86, 88, 92, 255), width=1)
    for r in (64, 92, 120, 148, 176):
        for c in (64, 92, 120, 148, 176):
            if 28 ** 2 < (r - 128) ** 2 + (c - 128) ** 2 < 74 ** 2:
                dr.polygon([(c, r - 6), (c + 6, r), (c, r + 6), (c - 6, r)], fill=(88, 90, 94, 255), outline=(34, 36, 40, 255))
                dr.line([(c - 4, r), (c, r - 4)], fill=(116, 118, 122, 255), width=1)
    # Center SF utility medallion & pry slots
    dr.ellipse([104, 104, 152, 152], fill=(64, 62, 58, 255), outline=(30, 32, 35, 255), width=3)
    dr.ellipse([112, 112, 144, 144], fill=(52, 54, 58, 255), outline=(96, 92, 84, 255), width=2)
    dr.rectangle([124, 38, 132, 47], fill=(22, 24, 26, 255))
    dr.rectangle([124, 209, 132, 218], fill=(22, 24, 26, 255))
    im = apply_weathering_rgba(im, seed=801, amp=22.0, rust_tint=0.22)
    im.save(OUT_DIR / "env_prop_utility_covers@4x.png", optimize=True)

    # 2. env_prop_vent_grate (384x256 @4x): recessed SF Muni/BART cast-iron subway grate
    # with deep dark pit interior, beveled cast bars, cross-tie ribs, and rust patina.
    im = Image.new("RGBA", (384, 256), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    # Outer concrete/iron kerb lip
    dr.rectangle([10, 14, 374, 242], fill=(58, 60, 64, 255), outline=(24, 24, 26, 255), width=5)
    dr.line([(14, 18), (370, 18)], fill=(104, 106, 108, 255), width=2)
    dr.line([(14, 18), (14, 238)], fill=(96, 98, 102, 255), width=2)
    # Deep recessed vent pit with gradient depth shadow
    dr.rectangle([24, 28, 360, 228], fill=(20, 22, 26, 255), outline=(74, 76, 80, 255), width=3)
    dr.rectangle([27, 31, 357, 56], fill=(12, 14, 17, 255))
    # Cross-beams under bars
    for cy in (82, 128, 174):
        dr.rectangle([26, cy - 5, 358, cy + 5], fill=(48, 50, 54, 255), outline=(26, 28, 32, 255))
    # Heavy forged vertical grate bars with top-left specular bevels
    for x in range(34, 352, 16):
        dr.rectangle([x, 30, x + 8, 226], fill=(74, 77, 82, 255), outline=(28, 30, 34, 255))
        dr.line([(x + 1, 31), (x + 1, 225)], fill=(112, 116, 120, 255), width=2)
        dr.line([(x + 7, 31), (x + 7, 225)], fill=(38, 40, 44, 255), width=1)
    # Center bolted tie plate
    dr.rectangle([24, 120, 360, 136], fill=(64, 67, 72, 255), outline=(28, 30, 34, 255), width=2)
    dr.line([(26, 122), (358, 122)], fill=(104, 106, 110, 255), width=2)
    for bx in (44, 128, 256, 340):
        dr.ellipse([bx - 4, 124, bx + 4, 132], fill=(96, 94, 90, 255), outline=(28, 30, 34, 255))
    im = apply_weathering_rgba(im, seed=802, amp=20.0, rust_tint=0.25)
    im.save(OUT_DIR / "env_prop_vent_grate@4x.png", optimize=True)

    # 3. env_prop_rail_strip (1024x256 @2x): weathered embedded SF Muni streetcar track
    # with cobblestone channel, flanged grooved steel rails, tie plates, rust, and
    # soft feathered end alpha so segments blend cleanly into asphalt without scissor cuts.
    im = Image.new("RGBA", (1024, 256), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    # Cobble bed channel
    dr.rectangle([0, 62, 1024, 194], fill=(66, 68, 74, 255))
    for r_idx, y in enumerate(range(64, 192, 16)):
        dr.line([(0, y), (1024, y)], fill=(44, 46, 50, 255), width=2)
        off = 16 if r_idx % 2 else 0
        for x in range(off, 1024, 32):
            dr.line([(x, y), (x, y + 16)], fill=(44, 46, 50, 255), width=2)
    # Flanking granite curb edges
    for cy in (62, 188):
        dr.rectangle([0, cy, 1024, cy + 6], fill=(96, 96, 94, 255))
        dr.line([(0, cy), (1024, cy)], fill=(46, 48, 52, 255), width=2)
    # Dual grooved Muni steel rails with dark flange slot, rust shoulder, and polished crown
    for ry in (84, 162):
        dr.rectangle([0, ry - 7, 1024, ry + 13], fill=(42, 40, 40, 255))  # groove + flange bed
        dr.rectangle([0, ry - 2, 1024, ry + 2], fill=(24, 25, 28, 255))  # dark flange slot
        dr.rectangle([0, ry + 2, 1024, ry + 9], fill=(138, 142, 148, 255))  # steel rail head
        dr.line([(0, ry + 3), (1024, ry + 3)], fill=(182, 186, 190, 255), width=2)  # worn glint
    im = apply_weathering_rgba(im, seed=803, amp=22.0, rust_tint=0.20)
    # Soft feathered alpha at left/right 36px ends so ends blend naturally into street paving
    arr = np.asarray(im, dtype=np.float32)
    fade = 36
    ramp = np.linspace(0.0, 1.0, fade, dtype=np.float32)
    arr[:, :fade, 3] *= ramp[None, :]
    arr[:, -fade:, 3] *= ramp[::-1][None, :]
    Image.fromarray(arr.astype(np.uint8), "RGBA").save(OUT_DIR / "env_prop_rail_strip@2x.png", optimize=True)


if __name__ == "__main__":
    build_ground_tiles()
    build_ground_plane_decals()
    print("Generated 7 weathered ground tiles + 3 weathered ground-plane decals.")
