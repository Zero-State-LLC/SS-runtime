#!/usr/bin/env python3
"""Resolution-aware D-124 painterly-inked post-pass for 320x320 Elite & 384x384 Boss sprites."""
from __future__ import annotations

import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter


def apply_postpass(raw_png: Path, final_png: Path) -> None:
    im = Image.open(raw_png).convert("RGBA")
    w, h = im.size
    arr = np.asarray(im, dtype=np.float32)
    rgb = np.clip((arr[..., :3] - 128.0) * 1.10 + 125.0, 0.0, 255.0)
    graded = Image.fromarray(np.concatenate([rgb, arr[..., 3:4]], axis=-1).astype(np.uint8), mode="RGBA")

    a_np = np.asarray(graded.split()[3], dtype=np.uint8)
    solid_mask = Image.fromarray(np.where(a_np >= 180, 255, 0).astype(np.uint8), mode="L")
    dilated = solid_mask.filter(ImageFilter.MaxFilter(5))
    outline_alpha = np.clip(np.asarray(dilated, dtype=np.int16) - np.asarray(solid_mask, dtype=np.int16), 0, 255).astype(np.uint8)
    outline_img = Image.new("RGBA", im.size, (18, 22, 26, 0))
    outline_img.putalpha(Image.fromarray(outline_alpha, mode="L"))

    # Anchor at (w/2, 7*h/8): (160, 280) for 320x320, (192, 336) for 384x384.
    ax, ay = w // 2, int(h * 0.875)
    rx, ry = int(w * 0.16), int(h * 0.042)
    shadow = Image.new("RGBA", im.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(shadow)
    draw.ellipse((ax - rx, ay - ry, ax + rx, ay + ry), fill=(12, 15, 18, 90))
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=4.5))

    composite = Image.alpha_composite(shadow, outline_img)
    composite = Image.alpha_composite(composite, graded)
    final_png.parent.mkdir(parents=True, exist_ok=True)
    composite.save(final_png, format="PNG", optimize=True, compress_level=9)


def main() -> None:
    if len(sys.argv) == 4 and sys.argv[1] == "--batch":
        raw_dir, final_dir = Path(sys.argv[2]), Path(sys.argv[3])
        for raw_png in sorted(raw_dir.glob("*.png")):
            apply_postpass(raw_png, final_dir / raw_png.name)
    elif len(sys.argv) == 3:
        apply_postpass(Path(sys.argv[1]), Path(sys.argv[2]))


if __name__ == "__main__":
    main()
