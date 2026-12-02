#!/usr/bin/env python3
"""Resolution-aware D-124 painterly-inked post-pass for 320x320 Elite & 384x384 Boss sprites."""
from __future__ import annotations

from collections import deque
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter


def _despeckle_alpha(arr: np.ndarray, min_pixels: int = 80) -> np.ndarray:
    """Remove tiny detached floating fragments while preserving all body/gear geometry."""
    mask = arr[..., 3] >= 12
    h, w = mask.shape
    visited = np.zeros((h, w), dtype=bool)
    out = arr.copy()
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
            if len(comp) < min_pixels:
                for cy, cx in comp:
                    out[cy, cx, :] = 0
    return out


def apply_postpass(raw_png: Path, final_png: Path) -> None:
    im = Image.open(raw_png).convert("RGBA")
    w, h = im.size
    arr = np.asarray(im, dtype=np.float32)
    arr = _despeckle_alpha(arr, min_pixels=80)
    rgb = np.clip((arr[..., :3] - 128.0) * 1.10 + 125.0, 0.0, 255.0)
    graded = Image.fromarray(np.concatenate([rgb, arr[..., 3:4]], axis=-1).astype(np.uint8), mode="RGBA")

    # Silky anti-aliased D-124 outer ink outline matching Player & Environment (zero harsh stair-stepping).
    a_chan = graded.split()[3]
    dilated = a_chan.filter(ImageFilter.MaxFilter(5))
    outline_alpha = np.clip(
        np.asarray(dilated, dtype=np.int16) - np.asarray(a_chan, dtype=np.int16), 0, 255
    ).astype(np.uint8)
    outline_soft = Image.fromarray(outline_alpha, mode="L").filter(ImageFilter.GaussianBlur(radius=0.45))
    outline_img = Image.new("RGBA", im.size, (18, 22, 26, 0))
    outline_img.putalpha(outline_soft)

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
