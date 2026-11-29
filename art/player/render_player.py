#!/usr/bin/env python3
"""Deterministic Blender 4.2 LTS renderer + scripted painterly-inked post-pass (D-129 / D-124).

Usage:
  ~/tools/blender-4.2/blender --background --factory-startup --python-exit-code 1 \
    --python art/player/render_player.py -- --mode gate-p --output /tmp/out.png
"""
from __future__ import annotations

import argparse
import math
import subprocess
import sys
import tempfile
from pathlib import Path
import bpy
import mathutils

ART_DIR = Path(__file__).resolve().parent
MASTER_BLEND = ART_DIR / "player_master.blend"
POSTPASS_SCRIPT = ART_DIR / "postpass.py"


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--mode", choices=["gate-p"], default="gate-p")
    p.add_argument("--facing", choices=["s", "e", "n", "w"], default="s")
    p.add_argument("--output", type=Path, required=True)
    return p.parse_args(argv)


def set_camera_facing(facing: str) -> None:
    cam_obj = bpy.data.objects["SpriteCam"]
    ortho_scale = cam_obj.data.ortho_scale
    z_look = (0.375 * ortho_scale) / math.cos(math.radians(45.0))
    dist = 8.0
    # s = front (-Y), e = character's left (+X), n = back (+Y), w = character's right (-X)
    angles = {"s": 0.0, "e": 90.0, "n": 180.0, "w": 270.0}
    rad = math.radians(angles[facing])
    x = math.sin(rad) * dist
    y = -math.cos(rad) * dist
    cam_obj.location = (x, y, z_look + dist)
    direction = mathutils.Vector((0.0, 0.0, z_look)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def apply_scripted_painterly_ink_postpass(raw_png: Path, final_png: Path) -> None:
    subprocess.run(
        ["python3", str(POSTPASS_SCRIPT), str(raw_png), str(final_png)],
        check=True,
    )


def main() -> None:
    args = parse_args()
    bpy.ops.wm.open_mainfile(filepath=str(MASTER_BLEND))
    set_camera_facing(args.facing)

    with tempfile.TemporaryDirectory() as tmp:
        raw_path = Path(tmp) / "raw.png"
        scene = bpy.context.scene
        scene.render.filepath = str(raw_path)
        bpy.ops.render.render(write_still=True)
        apply_scripted_painterly_ink_postpass(raw_path, args.output)


if __name__ == "__main__":
    main()
