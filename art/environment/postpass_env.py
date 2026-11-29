#!/usr/bin/env python3
"""D-124 painterly ink-outline post-pass (plus optional Captain Camera glow/shadow) for D-133 Environment assets."""
from __future__ import annotations

import argparse
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter


def process_one(raw_path: Path, out_path: Path, mode: str = "solid") -> None:
    im = Image.open(raw_path).convert("RGBA")
    arr = np.asarray(im, dtype=np.float32)
    alpha = arr[..., 3]
    solid = (alpha >= 180).astype(np.uint8) * 255
    outline_mask = np.asarray(Image.fromarray(solid).filter(ImageFilter.MaxFilter(5)), dtype=np.float32)
    ring = np.clip((outline_mask - alpha) / 255.0, 0.0, 1.0)

    out = arr.copy()
    ink = np.array([30.0, 28.0, 26.0], dtype=np.float32)
    for c in range(3):
        out[..., c] = out[..., c] * (1.0 - ring) + ink[c] * ring
    out[..., 3] = np.clip(np.maximum(alpha, outline_mask * 0.92), 0.0, 255.0)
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
    elif mode == "prop":
        # Subtle grounded ambient contact ellipse under upright street props
        bbox = res.getbbox()
        if bbox:
            x0, y0, x1, y1 = bbox
            w, h = res.size
            cx = (x0 + x1) // 2
            rx = max(14, int((x1 - x0) * 0.34))
            ry = max(6, int(rx * 0.34))
            cy = min(h - ry - 16, y1 - max(2, ry // 3))
            shadow = Image.new("RGBA", res.size, (0, 0, 0, 0))
            sd = ImageDraw.Draw(shadow)
            sd.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=(24, 24, 28, 64))
            shadow = shadow.filter(ImageFilter.GaussianBlur(6))
            res = Image.alpha_composite(shadow, res)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    res.save(out_path, optimize=True)


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("raw", type=Path)
    p.add_argument("out", type=Path)
    p.add_argument("--mode", choices=["solid", "prop", "captain_idle", "captain_active"], default="solid")
    args = p.parse_args()
    process_one(args.raw, args.out, args.mode)


if __name__ == "__main__":
    main()
