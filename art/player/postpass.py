#!/usr/bin/env python3
"""Scripted, deterministic D-124 painterly-inked post-pass applied identically to every exported frame.

Usage:
  Single file: python3 art/player/postpass.py <raw.png> <final.png>
  Batch dir:   python3 art/player/postpass.py --batch <raw_dir> <final_dir>
"""
from __future__ import annotations

import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter


def apply_postpass(raw_png: Path, final_png: Path) -> None:
    im = Image.open(raw_png).convert("RGBA")
    arr = np.asarray(im, dtype=np.float32)
    rgb = arr[..., :3]
    alpha = arr[..., 3:4]

    # Subtle matte painterly contrast curve preserving dark charcoal folds and muted ochre accents.
    rgb = np.clip((rgb - 128.0) * 1.10 + 125.0, 0.0, 255.0)
    graded = Image.fromarray(
        np.concatenate([rgb, alpha], axis=-1).astype(np.uint8), mode="RGBA"
    )

    # Crisp 2px dark-inked outer silhouette linework (0.5 logical px at 4x Retina, D-124).
    a_chan = graded.split()[3]
    dilated = a_chan.filter(ImageFilter.MaxFilter(5))
    outline_alpha = np.clip(
        np.asarray(dilated, dtype=np.int16) - np.asarray(a_chan, dtype=np.int16), 0, 255
    ).astype(np.uint8)
    outline_img = Image.new("RGBA", im.size, (18, 22, 26, 0))
    outline_img.putalpha(Image.fromarray(outline_alpha, mode="L"))

    # Soft grounded ambient contact shadow centered at anchor (128, 224).
    shadow = Image.new("RGBA", im.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(shadow)
    draw.ellipse((96, 214, 160, 232), fill=(12, 15, 18, 86))
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=4.0))

    composite = Image.alpha_composite(shadow, outline_img)
    composite = Image.alpha_composite(composite, graded)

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
