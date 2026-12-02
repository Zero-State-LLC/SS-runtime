#!/usr/bin/env python3
"""D-124 / OD-3 painterly ink-outline post-pass and grounded contact shadows for Environment assets."""
from __future__ import annotations

import argparse
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter


def _despeckle_alpha(arr: np.ndarray, min_pixels: int = 180) -> np.ndarray:
    """Remove tiny disconnected mesh dust (including faint alpha>=5 halos) deterministically."""
    mask = arr[..., 3] >= 5
    h, w = mask.shape
    visited = np.zeros((h, w), dtype=np.bool_)
    out = arr.copy()
    for y in range(h):
        xs = np.flatnonzero(mask[y] & ~visited[y])
        for x in xs:
            if visited[y, x]:
                continue
            stack = [(int(y), int(x))]
            visited[y, x] = True
            comp = []
            while stack:
                cy, cx = stack.pop()
                comp.append((cy, cx))
                for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                    if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not visited[ny, nx]:
                        visited[ny, nx] = True
                        stack.append((ny, nx))
            if len(comp) < min_pixels:
                for cy, cx in comp:
                    out[cy, cx, :] = 0.0
    return out


def process_one(raw_path: Path, out_path: Path, mode: str = "solid", shadow_path: Path | None = None) -> None:
    im = Image.open(raw_path).convert("RGBA")
    arr = np.asarray(im, dtype=np.float32)
    if mode == "prop":
        arr = _despeckle_alpha(arr, min_pixels=180)
    alpha = arr[..., 3]
    # Anti-aliased soft painterly ink ring: dilate continuous alpha (not binary threshold)
    # so curved silhouettes and isometric edges stay crisp without stair-step jaggies.
    alpha_u8 = np.clip(alpha, 0.0, 255.0).astype(np.uint8)
    dilated = np.asarray(
        Image.fromarray(alpha_u8).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(0.6)),
        dtype=np.float32,
    )
    ring = np.clip((dilated - alpha) / 255.0, 0.0, 1.0)

    out = arr.copy()
    ink = np.array([30.0, 28.0, 26.0], dtype=np.float32)
    for c in range(3):
        out[..., c] = out[..., c] * (1.0 - ring) + ink[c] * ring
    out[..., 3] = np.clip(np.maximum(alpha, dilated * 0.92), 0.0, 255.0)
    res = Image.fromarray(out.astype(np.uint8), "RGBA")

    if mode in ("captain_idle", "captain_active"):
        shadow = Image.new("RGBA", res.size, (0, 0, 0, 0))
        sd = ImageDraw.Draw(shadow)
        sd.ellipse([76, 336, 180, 368], fill=(24, 24, 28, 72))
        shadow = shadow.filter(ImageFilter.GaussianBlur(7))
        res = Image.alpha_composite(shadow, res)
        if mode == "captain_active":
            glow = Image.new("RGBA", res.size, (0, 0, 0, 0))
            gd = ImageDraw.Draw(glow)
            gd.ellipse([78, 56, 178, 152], fill=(235, 78, 48, 86))
            gd.ellipse([104, 82, 152, 128], fill=(255, 196, 110, 120))
            glow = glow.filter(ImageFilter.GaussianBlur(14))
            res = Image.alpha_composite(res, glow)
    elif mode == "prop" and shadow_path is not None:
        # Real 3D Cycles shadow-catcher ground pass: aligns contact & directional
        # shadows under every leg, base edge, and isometric corner with zero ink bleed.
        s_im = Image.open(shadow_path).convert("RGBA")
        s_raw = np.asarray(s_im, dtype=np.float32)
        s_alpha = np.clip(s_raw[..., 3] * 0.72, 0.0, 134.0)
        s_rgba = np.zeros_like(s_raw, dtype=np.uint8)
        s_rgba[..., 0] = 20
        s_rgba[..., 1] = 20
        s_rgba[..., 2] = 24
        s_rgba[..., 3] = s_alpha.astype(np.uint8)
        shadow = Image.fromarray(s_rgba, "RGBA").filter(ImageFilter.GaussianBlur(1.8))
        # Zero outer 6px border strictly and apply a wide 16px smooth feather ramp
        # so cast shadows decay invisibly with zero visible edge shelf.
        s_arr = np.asarray(shadow, dtype=np.uint8).copy()
        s_arr[:6, :, :] = 0
        s_arr[-6:, :, :] = 0
        s_arr[:, :6, :] = 0
        s_arr[:, -6:, :] = 0
        feather = min(16, max(6, min(s_arr.shape[0], s_arr.shape[1]) // 10))
        for i in range(feather):
            t = (i + 1) / float(feather + 1)
            scale = t * t * (3.0 - 2.0 * t)  # smoothstep
            s_arr[6 + i, :, 3] = (s_arr[6 + i, :, 3] * scale).astype(np.uint8)
            s_arr[-7 - i, :, 3] = (s_arr[-7 - i, :, 3] * scale).astype(np.uint8)
            s_arr[:, 6 + i, 3] = (s_arr[:, 6 + i, 3] * scale).astype(np.uint8)
            s_arr[:, -7 - i, 3] = (s_arr[:, -7 - i, 3] * scale).astype(np.uint8)
        shadow = Image.fromarray(s_arr, "RGBA")
        res = Image.alpha_composite(shadow, res)
    elif mode == "prop":
        bbox = res.getbbox()
        if bbox:
            x0, y0, x1, y1 = bbox
            w, h = res.size
            band_y0 = max(y0, y1 - max(8, int((y1 - y0) * 0.10)))
            band_alpha = np.asarray(res)[band_y0:y1, :, 3]
            xs = np.where(band_alpha > 40)[1]
            if len(xs) > 0:
                bx0, bx1 = int(xs.min()), int(xs.max())
                cx = (bx0 + bx1) // 2
                base_span = max(24, bx1 - bx0)
            else:
                cx = (x0 + x1) // 2
                base_span = max(24, int((x1 - x0) * 0.55))
            rx = min(w // 2 - 14, max(16, int(base_span * 0.56)))
            ry = min(max(6, int(rx * 0.28)), max(6, int(h * 0.045)))
            cy = min(h - ry - 12, y1 - max(1, ry // 4))
            if rx >= 8 and ry >= 4 and cy - ry >= 0:
                shadow = Image.new("RGBA", res.size, (0, 0, 0, 0))
                sd = ImageDraw.Draw(shadow)
                sd.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=(22, 22, 26, 74))
                shadow = shadow.filter(ImageFilter.GaussianBlur(4))
                s_arr = np.asarray(shadow, dtype=np.uint8).copy()
                s_arr[:6, :, :] = 0
                s_arr[-6:, :, :] = 0
                s_arr[:, :6, :] = 0
                s_arr[:, -6:, :] = 0
                shadow = Image.fromarray(s_arr, "RGBA")
                res = Image.alpha_composite(shadow, res)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    res.save(out_path, optimize=True)


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("raw", type=Path)
    p.add_argument("out", type=Path)
    p.add_argument("--mode", choices=["solid", "prop", "captain_idle", "captain_active"], default="solid")
    p.add_argument("--shadow", type=Path, default=None)
    args = p.parse_args()
    process_one(args.raw, args.out, args.mode, args.shadow)


if __name__ == "__main__":
    main()
