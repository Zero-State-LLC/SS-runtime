#!/usr/bin/env python3
"""Scripted, deterministic D-124 painterly-inked post-pass for Standard Enemy frames (256x256 @4x)."""
from __future__ import annotations

from collections import deque
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter


def _despeckle_alpha(arr: np.ndarray, min_pixels: int = 360) -> np.ndarray:
    """Keep the main body and any substantial connected structure, stripping floating Meshy blocks/feedhorns."""
    mask = arr[..., 3] >= 12
    h, w = mask.shape
    visited = np.zeros((h, w), dtype=bool)
    comps: list[list[tuple[int, int]]] = []
    for y in range(h):
        for x in range(w):
            if not mask[y, x] or visited[y, x]:
                continue
            q = deque([(y, x)])
            visited[y, x] = True
            comp: list[tuple[int, int]] = []
            while q:
                cy, cx = q.popleft()
                comp.append((cy, cx))
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        if dy == 0 and dx == 0:
                            continue
                        ny, nx = cy + dy, cx + dx
                        if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not visited[ny, nx]:
                            visited[ny, nx] = True
                            q.append((ny, nx))
            comps.append(comp)
    if not comps:
        return arr
    largest = max(len(c) for c in comps)
    threshold = max(min_pixels, int(largest * 0.04))
    out = arr.copy()
    for comp in comps:
        if len(comp) < threshold:
            for cy, cx in comp:
                out[cy, cx, :] = 0
    return out


def apply_postpass(raw_png: Path, final_png: Path, shadow_rx: int = 34, shadow_ry: int = 10) -> None:
    im = Image.open(raw_png).convert("RGBA")
    arr = np.asarray(im, dtype=np.float32)
    arr = _despeckle_alpha(arr, min_pixels=360)
    rgb = arr[..., :3]
    alpha = arr[..., 3:4]

    # Same matte painterly contrast curve as Player & Camera (D-124).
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

    # Soft grounded ambient contact shadow centered at anchor (128, 224).
    shadow = Image.new("RGBA", im.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(shadow)
    draw.ellipse((128 - shadow_rx, 224 - shadow_ry, 128 + shadow_rx, 224 + shadow_ry), fill=(12, 15, 18, 86))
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
