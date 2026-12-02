#!/usr/bin/env python3
"""Deterministic Blender 4.2.5 LTS renderer for the 16-frame high-detail Municipal Camera family (D-130).

Usage:
  Single frame:
    ~/tools/blender-4.2/blender --background --factory-startup --python-exit-code 1 \
      --python art/camera/render_camera.py -- --mode single --clip operationalIdle --frame 1 --output /tmp/out.png

  Full 16-frame family:
    ~/tools/blender-4.2/blender --background --factory-startup --python-exit-code 1 \
      --python art/camera/render_camera.py -- --mode family --out-dir art/camera/candidates/family
"""
from __future__ import annotations

import argparse
import math
import subprocess
import sys
import tempfile
from pathlib import Path
import bpy

ART_DIR = Path(__file__).resolve().parent
MASTER_BLEND = ART_DIR / "camera_master.blend"
POSTPASS_SCRIPT = ART_DIR / "postpass.py"

CAMERA_CLIPS: list[tuple[str, int]] = [
    ("operationalIdle", 4),
    ("hit", 2),
    ("criticalEnter", 3),
    ("destroy", 4),
    ("fieldOff", 1),
    ("destroyedIdle", 2),
]


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--mode", choices=["single", "family"], default="family")
    p.add_argument("--clip", type=str, default="operationalIdle")
    p.add_argument("--frame", type=int, default=1)
    p.add_argument("--output", type=Path)
    p.add_argument("--out-dir", type=Path)
    return p.parse_args(argv)


def set_vis(name: str, visible: bool) -> None:
    obj = bpy.data.objects.get(name)
    if obj is not None:
        obj.hide_render = not visible


def set_led(rgb: tuple[float, float, float], strength: float, visible: bool = True) -> None:
    set_vis("CameraStatusLED", visible)
    mat = bpy.data.materials.get("CameraStatusLED")
    if mat and mat.use_nodes:
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
            bsdf.inputs["Emission Color"].default_value = (*rgb, 1.0)
            bsdf.inputs["Emission Strength"].default_value = strength


def configure_state(clip: str, frame_1based: int) -> None:
    for name in ("CameraIntact", "CameraMastOnly", "CameraDomeHead", "CameraStatusLED",
                 "DeadCharCap", "ExposedWire_1", "ExposedWire_2", "ExposedWire_3"):
        set_vis(name, False)

    rig_root = bpy.data.objects["CameraRigRoot"]
    rig_root.rotation_euler = (0.0, 0.0, math.radians(-28.0))
    dome = bpy.data.objects["CameraDomeHead"]
    dome.rotation_euler = (0.0, 0.0, 0.0)
    dome.scale = (1.0, 1.0, 1.0)

    if clip == "operationalIdle":
        set_vis("CameraIntact", True)
        # Subtle micro-sweep yaw + cool-teal status indicator pulse across 4 frames.
        yaw_delta = [-2.5, 0.0, 2.5, 0.8][frame_1based - 1]
        led_s = [3.6, 5.4, 3.8, 2.2][frame_1based - 1]
        rig_root.rotation_euler = (0.0, 0.0, math.radians(-28.0 + yaw_delta))
        set_led((0.18, 0.88, 0.90), led_s, True)
        return

    if clip == "fieldOff":
        set_vis("CameraIntact", True)
        set_led((0.08, 0.10, 0.12), 0.0, False)
        return

    if clip == "hit":
        set_vis("CameraMastOnly", True)
        set_vis("CameraDomeHead", True)
        if frame_1based == 1:
            dome.rotation_euler = (math.radians(-10.0), math.radians(16.0), math.radians(-6.0))
            set_led((1.0, 0.68, 0.20), 6.2, True)
        else:
            # Persistent settled DAMAGED(2): sculpted dome visibly tilted & scorched on upright mast
            dome.rotation_euler = (math.radians(-6.0), math.radians(12.0), math.radians(-4.0))
            set_led((0.92, 0.64, 0.22), 3.4, True)
        return

    if clip == "criticalEnter":
        set_vis("CameraMastOnly", True)
        set_vis("CameraDomeHead", True)
        set_vis("ExposedWire_1", True)
        set_vis("ExposedWire_2", True)
        if frame_1based == 1:
            dome.rotation_euler = (math.radians(-14.0), math.radians(-14.0), math.radians(8.0))
            set_led((1.0, 0.42, 0.10), 7.5, True)
        elif frame_1based == 2:
            dome.rotation_euler = (math.radians(-10.0), math.radians(20.0), math.radians(-8.0))
            set_led((1.0, 0.34, 0.08), 4.5, True)
        else:
            # Persistent settled CRITICAL(1): heavily canted scorched dome + dangling copper conduits + warning amber
            dome.rotation_euler = (math.radians(-9.0), math.radians(18.0), math.radians(-6.0))
            set_led((1.0, 0.40, 0.10), 6.0, True)
        return

    if clip == "destroy":
        set_vis("CameraMastOnly", True)
        set_vis("DeadCharCap", True)
        set_vis("ExposedWire_1", True)
        set_vis("ExposedWire_2", True)
        set_vis("ExposedWire_3", True)
        if frame_1based == 1:
            set_vis("CameraDomeHead", True)
            dome.rotation_euler = (math.radians(-16.0), math.radians(22.0), math.radians(-10.0))
            set_led((1.0, 0.85, 0.45), 9.0, True)
        # Frames 2..4: sculpted dome completely sheared off, leaving headless charred mast + 2D painterly burst/plume!
        return

    if clip == "destroyedIdle":
        # Persistent DESTROYED(0): unmistakably headless charred mast + broken mount cap + hanging copper wires
        set_vis("CameraMastOnly", True)
        set_vis("DeadCharCap", True)
        set_vis("ExposedWire_1", True)
        set_vis("ExposedWire_2", True)
        set_vis("ExposedWire_3", True)
        return

    raise ValueError(f"Unknown camera clip: {clip}")


def main() -> None:
    args = parse_args()
    bpy.ops.wm.open_mainfile(filepath=str(MASTER_BLEND))
    scene = bpy.context.scene

    if args.mode == "single":
        assert args.output is not None, "--output required for --mode single"
        configure_state(args.clip, args.frame)
        bpy.context.view_layer.update()
        with tempfile.TemporaryDirectory() as tmp:
            raw_path = Path(tmp) / "raw.png"
            scene.render.filepath = str(raw_path)
            bpy.ops.render.render(write_still=True)
            subprocess.run(["python3", str(POSTPASS_SCRIPT), str(raw_path), str(args.output)], check=True)
        return

    assert args.out_dir is not None, "--out-dir required for --mode family"
    args.out_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        raw_dir = Path(tmp) / "raw"
        raw_dir.mkdir(parents=True, exist_ok=True)
        for clip_name, frame_count in CAMERA_CLIPS:
            for idx in range(1, frame_count + 1):
                configure_state(clip_name, idx)
                bpy.context.view_layer.update()
                fname = f"actor_camera_{clip_name}_none_{idx:02d}@4x.png"
                scene.render.filepath = str(raw_dir / fname)
                bpy.ops.render.render(write_still=True)
        subprocess.run(["python3", str(POSTPASS_SCRIPT), "--batch", str(raw_dir), str(args.out_dir)], check=True)


if __name__ == "__main__":
    main()
