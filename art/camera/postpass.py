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
    blur: float = 5.5,
    warm_bounce: bool = False,
) -> Image.Image:
    """Composite volumetric two-tone painterly SF fog-smoke wisps (lit upper rim + slate underside)."""
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    for dx, dy, rx, ry, alpha in puffs:
        x0, y0, x1, y1 = cx + dx - rx, cy + dy - ry, cx + dx + rx, cy + dy + ry
        # Cool slate shadow core
        draw.ellipse((x0, y0, x1, y1), fill=(52, 56, 62, alpha))
        # Soft sunlit fog highlight offset toward upper-left key sun
        draw.ellipse(
            (x0 + rx * 0.12, y0 + ry * 0.08, x1 - rx * 0.25, y1 - ry * 0.35),
            fill=(112, 118, 124, int(alpha * 0.65)),
        )
        if warm_bounce:
            draw.ellipse(
                (x0 + rx * 0.2, y0 + ry * 0.45, x1 - rx * 0.2, y1 - ry * 0.05),
                fill=(188, 112, 54, int(alpha * 0.45)),
            )
    layer = layer.filter(ImageFilter.GaussianBlur(radius=blur))
    return Image.alpha_composite(canvas, layer)


def add_sparks(
    canvas: Image.Image,
    cx: int,
    cy: int,
    rays: list[tuple[float, float, float, int]],
    core_radius: int = 0,
) -> Image.Image:
    """Composite tapered painterly cel-shaded electric arc flashes & ember streaks (no harsh vector starbursts)."""
    glow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    gdraw = ImageDraw.Draw(glow)
    if core_radius > 0:
        gdraw.ellipse(
            (cx - core_radius, cy - core_radius, cx + core_radius, cy + core_radius),
            fill=(242, 146, 48, 195),
        )
        gdraw.ellipse(
            (cx - core_radius // 2, cy - core_radius // 2, cx + core_radius // 2, cy + core_radius // 2),
            fill=(255, 240, 196, 245),
        )
    for ang_deg, r0, r1, width in rays:
        rad = math.radians(ang_deg)
        perp = rad + math.pi * 0.5
        half_w = max(1.4, width * 0.9)
        x0, y0 = cx + math.cos(rad) * r0, cy + math.sin(rad) * r0
        xm, ym = cx + math.cos(rad) * (r0 + (r1 - r0) * 0.35), cy + math.sin(rad) * (r0 + (r1 - r0) * 0.35)
        x1, y1 = cx + math.cos(rad) * r1, cy + math.sin(rad) * r1
        poly = [
            (x0, y0),
            (xm + math.cos(perp) * half_w, ym + math.sin(perp) * half_w),
            (x1, y1),
            (xm - math.cos(perp) * half_w, ym - math.sin(perp) * half_w),
        ]
        gdraw.polygon(poly, fill=(248, 158, 52, 185))
    glow_soft = glow.filter(ImageFilter.GaussianBlur(radius=2.8))

    crisp = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    cdraw = ImageDraw.Draw(crisp)
    for ang_deg, r0, r1, width in rays:
        rad = math.radians(ang_deg)
        perp = rad + math.pi * 0.5
        half_w = max(0.8, width * 0.55)
        x0, y0 = cx + math.cos(rad) * r0, cy + math.sin(rad) * r0
        xm, ym = cx + math.cos(rad) * (r0 + (r1 - r0) * 0.4), cy + math.sin(rad) * (r0 + (r1 - r0) * 0.4)
        x1, y1 = cx + math.cos(rad) * r1, cy + math.sin(rad) * r1
        poly = [
            (x0, y0),
            (xm + math.cos(perp) * half_w, ym + math.sin(perp) * half_w),
            (x1, y1),
            (xm - math.cos(perp) * half_w, ym - math.sin(perp) * half_w),
        ]
        cdraw.polygon(poly, fill=(255, 244, 206, 245))
        # Small detached glowing ember dot ahead of major sparks
        if r1 >= 22:
            ex, ey = cx + math.cos(rad) * (r1 + 4), cy + math.sin(rad) * (r1 + 4)
            cdraw.ellipse((ex - 1.5, ey - 1.5, ex + 1.5, ey + 1.5), fill=(255, 224, 138, 230))

    out = Image.alpha_composite(canvas, glow_soft)
    return Image.alpha_composite(out, crisp)


def add_debris_flecks(canvas: Image.Image, cx: int, cy: int, flecks: list[tuple[int, int, int, tuple[int, int, int]]]) -> Image.Image:
    """Composite soft-antialiased inked metallic housing shards during camera_destroy."""
    hi = Image.new("RGBA", (canvas.size[0] * 2, canvas.size[1] * 2), (0, 0, 0, 0))
    draw = ImageDraw.Draw(hi)
    for dx, dy, sz, rgb in flecks:
        x, y, s = (cx + dx) * 2, (cy + dy) * 2, sz * 2
        pts = [
            (x - s, y - s // 3),
            (x + s // 2, y - s),
            (x + s, y + s // 3),
            (x - s // 3, y + s // 2),
        ]
        draw.polygon(pts, fill=(*rgb, 245), outline=(22, 26, 30, 235), width=2)
    aa = hi.resize(canvas.size, Image.Resampling.LANCZOS)
    return Image.alpha_composite(canvas, aa)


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

    # Silky anti-aliased 2px dark-inked outer silhouette linework matching Player & Environment (D-124).
    a_chan = graded.split()[3]
    dilated = a_chan.filter(ImageFilter.MaxFilter(5))
    outline_alpha = np.clip(
        np.asarray(dilated, dtype=np.int16) - np.asarray(a_chan, dtype=np.int16), 0, 255
    ).astype(np.uint8)
    outline_soft = Image.fromarray(outline_alpha, mode="L").filter(ImageFilter.GaussianBlur(radius=0.45))
    outline_img = Image.new("RGBA", im.size, (18, 22, 26, 0))
    outline_img.putalpha(outline_soft)

    # Soft grounded ambient contact shadow centered at Camera base anchor (128, 352).
    shadow = Image.new("RGBA", im.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(shadow)
    draw.ellipse((92, 341, 164, 360), fill=(12, 15, 18, 92))
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=3.5))

    composite = Image.alpha_composite(shadow, outline_img)
    composite = Image.alpha_composite(composite, graded)

    # Composite painterly 2D atmospheric FX centered on the cantilevered dome head (~94, 166).
    tag = infer_fx_tag(final_png.name) if fx_tag == "auto" else fx_tag
    hx, hy = 94, 166
    if tag == "hit_none_01":
        composite = add_sparks(composite, hx - 8, hy, [(-150, 4, 22, 2), (-115, 5, 18, 1), (-20, 4, 20, 2), (25, 4, 16, 1)], core_radius=8)
    elif tag == "hit_none_02":
        composite = add_painterly_smoke(composite, hx, hy - 14, [(4, -6, 11, 8, 65), (12, -16, 9, 7, 42)], blur=5.0)
    elif tag == "criticalEnter_none_01":
        composite = add_painterly_smoke(composite, hx, hy - 14, [(0, -6, 16, 11, 125), (10, -20, 14, 10, 90)], blur=5.5, warm_bounce=True)
        composite = add_sparks(composite, hx + 6, hy + 6, [(-140, 4, 24, 2), (-65, 5, 22, 2), (10, 4, 24, 2), (55, 5, 20, 1)], core_radius=10)
    elif tag == "criticalEnter_none_02":
        composite = add_painterly_smoke(composite, hx, hy - 18, [(4, -8, 18, 12, 130), (14, -26, 16, 11, 95), (22, -42, 12, 9, 55)], blur=5.5, warm_bounce=True)
        composite = add_sparks(composite, hx + 8, hy + 4, [(-125, 4, 20, 1), (-30, 5, 18, 2), (40, 4, 16, 1)], core_radius=7)
    elif tag == "criticalEnter_none_03":
        composite = add_painterly_smoke(composite, hx, hy - 20, [(4, -8, 18, 12, 128), (15, -26, 16, 11, 92), (22, -44, 13, 9, 55)], blur=5.5, warm_bounce=True)
        composite = add_sparks(composite, hx + 6, hy + 6, [(-45, 3, 15, 1), (20, 3, 14, 1)], core_radius=5)
    elif tag == "destroy_none_01":
        composite = add_painterly_smoke(composite, hx, hy - 6, [(-6, -4, 20, 15, 115), (10, -12, 18, 14, 95)], blur=5.5, warm_bounce=True)
        composite = add_sparks(
            composite, hx, hy,
            [(a, 6, 30 + (a % 12), 2) for a in (-165, -130, -90, -45, -10, 30, 75, 125)],
            core_radius=18,
        )
    elif tag == "destroy_none_02":
        composite = add_painterly_smoke(composite, hx, hy - 10, [(-10, -8, 28, 20, 165), (14, -18, 26, 18, 145), (0, -34, 22, 16, 110)], blur=6.5, warm_bounce=True)
        composite = add_sparks(
            composite, hx, hy,
            [(a, 9, 34 + (a % 10), 2) for a in (-155, -110, -65, -20, 25, 70, 115)],
            core_radius=14,
        )
        composite = add_debris_flecks(composite, hx, hy, [(-28, -22, 4, (172, 168, 158)), (30, -16, 4, (72, 78, 84)), (-22, 20, 3, (54, 58, 62)), (26, 18, 3, (165, 160, 152))])
    elif tag == "destroy_none_03":
        composite = add_painterly_smoke(composite, hx, hy - 18, [(-8, -10, 30, 22, 155), (14, -26, 28, 20, 135), (4, -44, 24, 18, 95), (18, -58, 18, 14, 55)], blur=7.0)
        composite = add_debris_flecks(composite, hx, hy, [(-38, -10, 4, (168, 164, 154)), (40, -4, 4, (72, 78, 84)), (-28, 30, 3, (54, 58, 62)), (32, 28, 3, (160, 155, 148))])
    elif tag == "destroy_none_04":
        composite = add_painterly_smoke(composite, hx, hy - 22, [(2, -10, 22, 16, 110), (14, -28, 22, 16, 85), (8, -46, 18, 13, 50)], blur=7.0)
    elif tag == "destroyedIdle_none_01":
        composite = add_painterly_smoke(composite, hx + 2, hy - 12, [(0, -4, 13, 9, 86), (10, -20, 12, 9, 58), (18, -36, 9, 7, 34)], blur=5.0)
    elif tag == "destroyedIdle_none_02":
        composite = add_painterly_smoke(composite, hx + 6, hy - 18, [(6, -12, 14, 10, 82), (18, -30, 13, 10, 56), (26, -48, 10, 8, 30)], blur=5.0, warm_bounce=True)
        composite = add_sparks(composite, hx + 4, hy + 2, [(-55, 3, 12, 1), (35, 3, 11, 1)], core_radius=4)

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
