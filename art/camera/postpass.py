#!/usr/bin/env python3
"""Scripted, deterministic D-124 painterly-inked post-pass + atmospheric 2D FX for Municipal Camera (256x384 @4x)."""
from __future__ import annotations

import math
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter


def add_painterly_smoke(
    canvas: Image.Image,
    cx: int,
    cy: int,
    puffs: list[tuple[int, int, int, int, int]],
    blur: float = 7.0,
) -> Image.Image:
    """Composite soft multi-layered painterly charcoal smoke wisps (zero hard ink rings)."""
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    for dx, dy, rx, ry, alpha in puffs:
        x0, y0, x1, y1 = cx + dx - rx, cy + dy - ry, cx + dx + rx, cy + dy + ry
        draw.ellipse((x0, y0, x1, y1), fill=(46, 50, 54, alpha))
    layer = layer.filter(ImageFilter.GaussianBlur(radius=blur))
    return Image.alpha_composite(canvas, layer)


def add_sparks(
    canvas: Image.Image,
    cx: int,
    cy: int,
    rays: list[tuple[float, float, float, int]],
    core_radius: int = 0,
) -> Image.Image:
    """Composite crisp directional warm-amber electric spark streaks + soft glow halo."""
    glow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    gdraw = ImageDraw.Draw(glow)
    if core_radius > 0:
        gdraw.ellipse((cx - core_radius, cy - core_radius, cx + core_radius, cy + core_radius), fill=(255, 195, 92, 220))
        gdraw.ellipse((cx - core_radius // 2, cy - core_radius // 2, cx + core_radius // 2, cy + core_radius // 2), fill=(255, 245, 210, 255))
    for ang_deg, r0, r1, width in rays:
        rad = math.radians(ang_deg)
        x0, y0 = cx + math.cos(rad) * r0, cy + math.sin(rad) * r0
        x1, y1 = cx + math.cos(rad) * r1, cy + math.sin(rad) * r1
        gdraw.line([(x0, y0), (x1, y1)], fill=(255, 178, 66, 200), width=width + 2)
    glow_soft = glow.filter(ImageFilter.GaussianBlur(radius=3.0))

    crisp = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    cdraw = ImageDraw.Draw(crisp)
    for ang_deg, r0, r1, width in rays:
        rad = math.radians(ang_deg)
        x0, y0 = cx + math.cos(rad) * r0, cy + math.sin(rad) * r0
        x1, y1 = cx + math.cos(rad) * r1, cy + math.sin(rad) * r1
        cdraw.line([(x0, y0), (x1, y1)], fill=(255, 242, 195, 255), width=max(1, width))

    out = Image.alpha_composite(canvas, glow_soft)
    return Image.alpha_composite(out, crisp)


def add_debris_flecks(canvas: Image.Image, cx: int, cy: int, flecks: list[tuple[int, int, int, tuple[int, int, int]]]) -> Image.Image:
    """Composite crisp inked metallic debris shards during camera_destroy."""
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    for dx, dy, sz, rgb in flecks:
        pts = [(cx + dx - sz, cy + dy - sz // 2), (cx + dx + sz, cy + dy - sz), (cx + dx + sz // 2, cy + dy + sz), (cx + dx - sz // 2, cy + dy + sz // 2)]
        draw.polygon(pts, fill=(*rgb, 255), outline=(18, 22, 26, 255))
    return Image.alpha_composite(canvas, layer)


def infer_fx_tag(filename: str) -> str:
    stem = Path(filename).stem
    for prefix in ("actor_camera_hit_none_01", "actor_camera_hit_none_02",
                   "actor_camera_criticalEnter_none_01", "actor_camera_criticalEnter_none_02", "actor_camera_criticalEnter_none_03",
                   "actor_camera_destroy_none_01", "actor_camera_destroy_none_02", "actor_camera_destroy_none_03", "actor_camera_destroy_none_04",
                   "actor_camera_destroyedIdle_none_01", "actor_camera_destroyedIdle_none_02"):
        if stem.startswith(prefix):
            return prefix.replace("actor_camera_", "")
    return "none"


def apply_postpass(raw_png: Path, final_png: Path, fx_tag: str = "auto") -> None:
    im = Image.open(raw_png).convert("RGBA")
    arr = np.asarray(im, dtype=np.float32)
    rgb = arr[..., :3]
    alpha = arr[..., 3:4]

    # Same matte painterly contrast curve as Player D-124 post-pass.
    rgb = np.clip((rgb - 128.0) * 1.10 + 125.0, 0.0, 255.0)
    graded = Image.fromarray(
        np.concatenate([rgb, alpha], axis=-1).astype(np.uint8), mode="RGBA"
    )

    # Crisp 2px dark-inked outer silhouette linework on solid geometry only.
    a_np = np.asarray(graded.split()[3], dtype=np.uint8)
    solid_mask = Image.fromarray(np.where(a_np >= 180, 255, 0).astype(np.uint8), mode="L")
    dilated = solid_mask.filter(ImageFilter.MaxFilter(5))
    outline_alpha = np.clip(
        np.asarray(dilated, dtype=np.int16) - np.asarray(solid_mask, dtype=np.int16), 0, 255
    ).astype(np.uint8)
    outline_img = Image.new("RGBA", im.size, (18, 22, 26, 0))
    outline_img.putalpha(Image.fromarray(outline_alpha, mode="L"))

    # Soft grounded ambient contact shadow centered at Camera base anchor (128, 352).
    shadow = Image.new("RGBA", im.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(shadow)
    draw.ellipse((92, 341, 164, 360), fill=(12, 15, 18, 92))
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=3.5))

    composite = Image.alpha_composite(shadow, outline_img)
    composite = Image.alpha_composite(composite, graded)

    # Composite crisp painterly 2D atmospheric FX centered on the cantilevered dome head (~94, 166).
    tag = infer_fx_tag(final_png.name) if fx_tag == "auto" else fx_tag
    hx, hy = 94, 166
    if tag == "hit_none_01":
        composite = add_sparks(composite, hx - 8, hy, [(-150, 4, 24, 2), (-115, 5, 20, 1), (-20, 4, 22, 2), (25, 4, 18, 1)], core_radius=9)
    elif tag == "hit_none_02":
        composite = add_painterly_smoke(composite, hx, hy - 14, [(4, -6, 12, 8, 70), (12, -16, 10, 7, 45)], blur=6.0)
    elif tag == "criticalEnter_none_01":
        composite = add_painterly_smoke(composite, hx, hy - 16, [(0, -6, 16, 11, 115), (10, -18, 14, 10, 80)], blur=6.5)
        composite = add_sparks(composite, hx + 6, hy + 4, [(-140, 4, 28, 2), (-65, 5, 24, 2), (10, 4, 26, 2), (55, 5, 22, 1), (135, 4, 20, 1)], core_radius=11)
    elif tag == "criticalEnter_none_02":
        composite = add_painterly_smoke(composite, hx, hy - 20, [(4, -8, 18, 12, 120), (14, -24, 16, 11, 85), (22, -38, 12, 9, 50)], blur=7.0)
        composite = add_sparks(composite, hx + 8, hy + 2, [(-125, 4, 22, 1), (-30, 5, 20, 2), (40, 4, 18, 1)], core_radius=7)
    elif tag == "criticalEnter_none_03":
        composite = add_painterly_smoke(composite, hx, hy - 20, [(4, -8, 17, 11, 115), (14, -24, 16, 11, 82), (20, -40, 13, 9, 48)], blur=7.0)
        composite = add_sparks(composite, hx + 6, hy + 4, [(-45, 3, 15, 1), (20, 3, 14, 1)], core_radius=5)
    elif tag == "destroy_none_01":
        composite = add_sparks(
            composite, hx, hy,
            [(a, 6, 36 + (a % 14), 2) for a in (-165, -135, -95, -55, -15, 25, 65, 115, 155)],
            core_radius=22,
        )
    elif tag == "destroy_none_02":
        composite = add_painterly_smoke(composite, hx, hy - 10, [(-10, -8, 28, 20, 165), (14, -18, 26, 18, 145), (0, -32, 22, 16, 105)], blur=8.0)
        composite = add_sparks(
            composite, hx, hy,
            [(a, 10, 44 + (a % 12), 2) for a in (-160, -120, -75, -30, 15, 55, 105, 145)],
            core_radius=18,
        )
        composite = add_debris_flecks(composite, hx, hy, [(-30, -24, 5, (180, 176, 166)), (34, -18, 5, (72, 78, 84)), (-24, 22, 4, (54, 58, 62)), (28, 20, 4, (175, 170, 160))])
    elif tag == "destroy_none_03":
        composite = add_painterly_smoke(composite, hx, hy - 18, [(-8, -10, 30, 22, 155), (14, -26, 28, 20, 135), (4, -44, 24, 18, 95), (18, -58, 18, 14, 55)], blur=8.5)
        composite = add_debris_flecks(composite, hx, hy, [(-42, -10, 4, (175, 170, 160)), (44, -4, 4, (72, 78, 84)), (-32, 34, 3, (54, 58, 62)), (36, 32, 3, (165, 160, 152))])
    elif tag == "destroy_none_04":
        composite = add_painterly_smoke(composite, hx, hy - 22, [(2, -10, 22, 16, 110), (14, -28, 22, 16, 85), (8, -46, 18, 13, 50)], blur=8.5)
    elif tag == "destroyedIdle_none_01":
        composite = add_painterly_smoke(composite, hx + 4, hy - 14, [(2, -6, 12, 8, 72), (10, -20, 11, 8, 45)], blur=6.5)
    elif tag == "destroyedIdle_none_02":
        composite = add_painterly_smoke(composite, hx + 4, hy - 16, [(6, -10, 12, 8, 68), (15, -26, 11, 8, 42)], blur=6.5)

    final_png.parent.mkdir(parents=True, exist_ok=True)
    composite.save(final_png, format="PNG", optimize=True, compress_level=9)


def main() -> None:
    if len(sys.argv) == 4 and sys.argv[1] == "--batch":
        raw_dir = Path(sys.argv[2])
        final_dir = Path(sys.argv[3])
        for raw_png in sorted(raw_dir.glob("*.png")):
            apply_postpass(raw_png, final_dir / raw_png.name)
    elif len(sys.argv) == 3:
        apply_postpass(Path(sys.argv[1]), Path(sys.argv[2]))
    else:
        raise SystemExit(
            "Usage: postpass.py <raw.png> <final.png> | postpass.py --batch <raw_dir> <final_dir>"
        )


if __name__ == "__main__":
    main()
