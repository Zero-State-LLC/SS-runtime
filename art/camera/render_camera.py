#!/usr/bin/env python3
"""Deterministic Blender 4.2.5 LTS renderer for the 16-frame Municipal Camera family (D-130 / BP-004).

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


def set_collection_visible(name: str, visible: bool) -> None:
    col = bpy.data.collections.get(name)
    if col:
        col.hide_render = not visible
        for obj in col.objects:
            obj.hide_render = not visible


def set_led(rgb: tuple[float, float, float], strength: float) -> None:
    mat = bpy.data.materials.get("SF_StatusLED")
    if mat and mat.use_nodes:
        nt = mat.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        if bsdf:
            for link in list(bsdf.inputs["Base Color"].links):
                nt.links.remove(link)
            bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
            bsdf.inputs["Emission Color"].default_value = (*rgb, 1.0)
            bsdf.inputs["Emission Strength"].default_value = strength


def set_spark_strength(strength: float) -> None:
    mat = bpy.data.materials.get("SF_ImpactSpark")
    if mat and mat.use_nodes:
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Emission Strength"].default_value = strength


def configure_state(clip: str, frame_1based: int) -> None:
    """Configure modular Camera collections, dome pivot tilt, LED, and FX for (clip, frame)."""
    for cname in ("DomeIntact", "DamageOverlay", "CriticalOverlay", "DestroyFX", "DestroyedRemnant"):
        set_collection_visible(cname, False)

    pivot = bpy.data.objects["DomePivot"]
    pivot.location = (0.0, -0.24, 2.54)
    pivot.rotation_euler = (0.0, 0.0, 0.0)
    lens = bpy.data.objects["Dome_LensEye"]
    glint = bpy.data.objects["Dome_LensGlint"]
    lens.location = (0.0, -0.39, 2.47)
    glint.location = (0.0, -0.432, 2.455)
    set_spark_strength(7.5)

    if clip == "operationalIdle":
        set_collection_visible("DomeIntact", True)
        # Subtle optical head micro-sweep + cool teal-cyan status LED pulse across 4 frames.
        sweep = [-0.045, 0.0, 0.045, 0.015][frame_1based - 1]
        led_s = [3.2, 4.8, 3.6, 2.2][frame_1based - 1]
        lens.location = (sweep, -0.39, 2.47)
        glint.location = (sweep * 1.15, -0.432, 2.455)
        pivot.rotation_euler = (0.0, 0.0, math.radians(sweep * 65.0))
        set_led((0.20, 0.84, 0.88), led_s)
        return

    if clip == "hit":
        set_collection_visible("DomeIntact", True)
        set_collection_visible("DamageOverlay", True)
        if frame_1based == 1:
            # Impact recoil + brief spark flash
            pivot.rotation_euler = (math.radians(-10.0), math.radians(15.0), math.radians(-8.0))
            set_led((0.95, 0.65, 0.18), 6.0)
            bpy.data.objects["Crit_SparkCore"].hide_render = False
            bpy.data.objects["Crit_SparkCore"].location = (-0.18, -0.40, 2.66)
        else:
            # Persistent settled DAMAGED(2) state: skewed sunshield/housing + dark scorch + amber-teal status
            pivot.rotation_euler = (math.radians(-5.0), math.radians(10.0), math.radians(-4.0))
            set_led((0.88, 0.66, 0.24), 3.4)
        return

    if clip == "criticalEnter":
        set_collection_visible("DomeIntact", True)
        set_collection_visible("DamageOverlay", True)
        set_collection_visible("CriticalOverlay", True)
        s1 = bpy.data.objects["Crit_Smoke_1"]
        s2 = bpy.data.objects["Crit_Smoke_2"]
        sp = bpy.data.objects["Crit_SparkCore"]
        if frame_1based == 1:
            pivot.rotation_euler = (math.radians(-12.0), math.radians(-14.0), math.radians(10.0))
            set_led((1.0, 0.45, 0.12), 7.0)
            sp.scale = (1.6, 1.6, 1.6)
            s1.location = (0.12, -0.26, 2.86)
            s2.location = (0.18, -0.24, 2.96)
        elif frame_1based == 2:
            pivot.rotation_euler = (math.radians(-8.0), math.radians(16.0), math.radians(-6.0))
            set_led((1.0, 0.36, 0.10), 4.2)
            sp.scale = (1.1, 1.1, 1.1)
            s1.location = (0.15, -0.26, 2.94)
            s2.location = (0.24, -0.22, 3.08)
        else:
            # Persistent settled CRITICAL(1) state: broken bezel, exposed copper conduit, amber warning, rising smoke
            pivot.rotation_euler = (math.radians(-7.0), math.radians(14.0), math.radians(-5.0))
            set_led((1.0, 0.44, 0.12), 5.6)
            sp.scale = (0.85, 0.85, 0.85)
            s1.location = (0.14, -0.26, 2.94)
            s2.location = (0.22, -0.22, 3.12)
        return

    if clip == "destroy":
        set_collection_visible("DestroyFX", True)
        flash = bpy.data.objects["FX_FlashCore"]
        sm_a = bpy.data.objects["FX_Smoke_A"]
        sm_b = bpy.data.objects["FX_Smoke_B"]
        sm_c = bpy.data.objects["FX_Smoke_C"]
        shards = [bpy.data.objects[f"FX_Shard_{i}"] for i in range(1, 6)]
        if frame_1based == 1:
            # Initial shatter flash
            set_collection_visible("DomeIntact", True)
            set_collection_visible("DamageOverlay", True)
            pivot.rotation_euler = (math.radians(-14.0), math.radians(18.0), math.radians(-10.0))
            set_led((1.0, 0.85, 0.45), 9.0)
            flash.hide_render = False
            flash.scale = (1.15, 1.0, 1.0)
            for s in shards:
                s.hide_render = True
            sm_a.hide_render = sm_b.hide_render = sm_c.hide_render = True
        elif frame_1based == 2:
            # Mid-explosion: shards flying outward + bright flash + smoke bloom
            set_collection_visible("DestroyedRemnant", True)
            flash.hide_render = False
            flash.scale = (1.35, 1.1, 1.1)
            for s in shards:
                s.hide_render = False
            sm_a.hide_render = False
            sm_b.hide_render = False
            sm_c.hide_render = True
        elif frame_1based == 3:
            # Flash gone, tall smoke plume + outer shards clearing
            set_collection_visible("DestroyedRemnant", True)
            flash.hide_render = True
            for idx, s in enumerate(shards):
                s.hide_render = idx in (2, 4)
                s.location.z -= 0.14
                s.location.x *= 1.18
            sm_a.hide_render = False
            sm_b.hide_render = False
            sm_c.hide_render = False
        else:
            # Settling smoke over charred empty bracket
            set_collection_visible("DestroyedRemnant", True)
            flash.hide_render = True
            for s in shards:
                s.hide_render = True
            sm_a.hide_render = True
            sm_b.hide_render = False
            sm_b.location = (0.10, -0.22, 3.08)
            sm_c.hide_render = False
            sm_c.location = (-0.04, -0.24, 3.24)
        return

    if clip == "fieldOff":
        # Unpowered dark dome (zero LED glow, powered-down optic)
        set_collection_visible("DomeIntact", True)
        set_led((0.10, 0.12, 0.14), 0.0)
        return

    if clip == "destroyedIdle":
        # Persistent DESTROYED(0) state: charred empty mount + limp conduit + faint drifting smoke wisp
        set_collection_visible("DestroyedRemnant", True)
        w1 = bpy.data.objects["Dead_Wisp_1"]
        w2 = bpy.data.objects["Dead_Wisp_2"]
        if frame_1based == 1:
            w1.location = (0.04, -0.24, 2.84)
            w2.location = (0.10, -0.22, 2.98)
        else:
            w1.location = (0.08, -0.24, 2.90)
            w2.location = (0.16, -0.22, 3.08)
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
