#!/usr/bin/env python3
"""Deterministic Blender 4.2.5 LTS renderer for Elite (164f @ 320x320) & Boss (220f @ 384x384) (D-132)."""
from __future__ import annotations

import argparse
import math
import subprocess
import sys
import tempfile
from pathlib import Path
import bpy
import mathutils

ENEMIES_DIR = Path(__file__).resolve().parent
POSTPASS_SCRIPT = ENEMIES_DIR / "postpass_scaled.py"

CLIPS: dict[str, list[tuple[str, int]]] = {
    "improperSearchDaemon": [
        ("pursuit", 8), ("queryTelegraph", 6), ("queryResolve", 2),
        ("dashTelegraph", 6), ("dash", 6), ("recover", 4), ("hurt", 3), ("defeat", 6),
    ],
    "algorithmicModerate": [
        ("idle", 4), ("move", 8), ("safetyRationale", 6), ("narrowTailoring", 6),
        ("temporaryOrder", 8), ("independentReview", 8), ("phaseTransition", 6),
        ("stagger", 3), ("defeat", 6),
    ],
}

FACING_AZIMUTHS: dict[str, float] = {"s": 0.0, "e": -90.0, "n": 180.0, "w": 90.0}
BASE_LIGHT_ROTATIONS: dict[str, tuple[float, float, float]] = {
    "CivicKeySun": (math.radians(42.0), math.radians(-15.0), math.radians(-32.0)),
    "CivicRimSun": (math.radians(55.0), math.radians(20.0), math.radians(145.0)),
}


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--actor", choices=list(CLIPS.keys()), required=True)
    p.add_argument("--facing", choices=["n", "e", "s", "w"], default="s")
    p.add_argument("--mode", choices=["family", "single"], default="family")
    p.add_argument("--clip", default="pursuit")
    p.add_argument("--frame", type=int, default=1)
    p.add_argument("--output", type=Path, default=None)
    p.add_argument("--out-dir", type=Path, default=None)
    return p.parse_args(argv)


def set_camera_and_lighting(facing: str) -> None:
    cam_obj = bpy.data.objects["SpriteCam"]
    ortho = cam_obj.data.ortho_scale
    z_look = (0.375 * ortho) / math.cos(math.radians(45.0))
    dist = 8.0
    rad = math.radians(FACING_AZIMUTHS[facing])
    cam_obj.location = (math.sin(rad) * dist, -math.cos(rad) * dist, z_look + dist)
    direction = mathutils.Vector((0.0, 0.0, z_look)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    for lname, (rx, ry, rz) in BASE_LIGHT_ROTATIONS.items():
        if lname in bpy.data.objects:
            bpy.data.objects[lname].rotation_euler = (rx, ry, rz + rad)


def reset_pose(arm_obj: bpy.types.Object) -> None:
    for pb in arm_obj.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = (0.0, 0.0, 0.0)


def add_rot(arm_obj: bpy.types.Object, bname: str, rx=0.0, ry=0.0, rz=0.0) -> None:
    pb = arm_obj.pose.bones[bname]
    r_rest = pb.bone.matrix_local.to_3x3()
    r_world = mathutils.Euler((math.radians(rx), math.radians(ry), math.radians(rz)), "XYZ").to_matrix()
    pb.rotation_euler = (pb.rotation_euler.to_matrix() @ (r_rest.transposed() @ r_world @ r_rest)).to_euler("XYZ")


def set_loc(arm_obj: bpy.types.Object, bname: str, dx=0.0, dy=0.0, dz=0.0) -> None:
    pb = arm_obj.pose.bones[bname]
    pb.location = pb.bone.matrix_local.to_3x3().transposed() @ mathutils.Vector((dx, dy, dz))


def ground_armature(arm_obj: bpy.types.Object) -> None:
    bpy.context.view_layer.update()
    probes = ("shin_R", "shin_L", "head", "forearm_R", "forearm_L")
    min_z = min(min((arm_obj.matrix_world @ arm_obj.pose.bones[b].head).z, (arm_obj.matrix_world @ arm_obj.pose.bones[b].tail).z) for b in probes)
    sole_z = min_z - 0.06
    if sole_z < 0.0:
        pb = arm_obj.pose.bones["root"]
        r_rest = pb.bone.matrix_local.to_3x3()
        w = r_rest @ pb.location
        w.z += -sole_z
        pb.location = r_rest.transposed() @ w
        bpy.context.view_layer.update()


def apply_pose(arm_obj: bpy.types.Object, clip: str, idx: int, n: int) -> None:
    reset_pose(arm_obj)
    t = idx / float(n)
    a = 2.0 * math.pi * t
    c, s = math.cos(a), math.sin(a)
    p = (idx + 1) / float(n)

    if clip == "idle":
        if idx > 0:
            set_loc(arm_obj, "pelvis", dz=-0.015 * abs(s))
            add_rot(arm_obj, "chest", rx=2.0 * s, rz=2.5 * c)
            add_rot(arm_obj, "head", rx=-1.5 * s, rz=-2.5 * c)
    elif clip in ("move", "pursuit"):
        amp = 15.0 if clip == "move" else 17.5
        add_rot(arm_obj, "thigh_R", rx=-amp * c)
        add_rot(arm_obj, "shin_R", rx=10.0 + 28.0 * max(0.0, -s))
        add_rot(arm_obj, "thigh_L", rx=amp * c)
        add_rot(arm_obj, "shin_L", rx=10.0 + 28.0 * max(0.0, s))
        set_loc(arm_obj, "pelvis", dy=-0.02, dz=-0.02 + 0.025 * abs(s))
        add_rot(arm_obj, "spine", rx=6.5, rz=-4.0 * c)
        add_rot(arm_obj, "chest", rx=3.5, rz=-6.5 * c)
        add_rot(arm_obj, "head", rx=-7.0, rz=4.0 * c)
        add_rot(arm_obj, "upper_arm_R", rx=18.0 * c)
        add_rot(arm_obj, "upper_arm_L", rx=-18.0 * c)
        add_rot(arm_obj, "forearm_R", rx=-22.0)
        add_rot(arm_obj, "forearm_L", rx=-22.0)
    elif clip in ("queryTelegraph", "safetyRationale", "narrowTailoring"):
        # Authoritative forward scanner/command gesture
        w = math.sin(math.pi * p)
        add_rot(arm_obj, "spine", rx=4.0 * w, rz=-8.0 * w)
        add_rot(arm_obj, "upper_arm_R", rx=-52.0 * p, ry=-10.0 * w)
        add_rot(arm_obj, "forearm_R", rx=-34.0 * p)
        add_rot(arm_obj, "upper_arm_L", rx=-18.0 * w if clip == "narrowTailoring" else 8.0 * w)
        add_rot(arm_obj, "head", rx=-4.0 * w, rz=5.0 * w)
    elif clip in ("queryResolve",):
        k = 1.0 if idx == 0 else 0.55
        add_rot(arm_obj, "spine", rx=10.0 * k, rz=12.0 * k)
        add_rot(arm_obj, "upper_arm_R", rx=-64.0 * k)
        add_rot(arm_obj, "forearm_R", rx=-14.0 * k)
    elif clip in ("dashTelegraph",):
        set_loc(arm_obj, "root", dz=0.08 * p)
        set_loc(arm_obj, "pelvis", dy=0.03 * p, dz=-0.06 * p)
        add_rot(arm_obj, "spine", rx=13.0 * p)
        add_rot(arm_obj, "thigh_R", rx=-18.0 * p)
        add_rot(arm_obj, "shin_R", rx=26.0 * p)
        add_rot(arm_obj, "thigh_L", rx=10.0 * p)
        add_rot(arm_obj, "shin_L", rx=20.0 * p)
        add_rot(arm_obj, "upper_arm_R", rx=24.0 * p)
        add_rot(arm_obj, "upper_arm_L", rx=24.0 * p)
    elif clip in ("dash",):
        set_loc(arm_obj, "root", dz=0.10)
        set_loc(arm_obj, "pelvis", dy=-0.03, dz=-0.06 + 0.02 * abs(s))
        add_rot(arm_obj, "spine", rx=18.0)
        add_rot(arm_obj, "head", rx=-14.0)
        add_rot(arm_obj, "thigh_R", rx=-20.0 * c)
        add_rot(arm_obj, "shin_R", rx=12.0 + 26.0 * max(0.0, -s))
        add_rot(arm_obj, "thigh_L", rx=20.0 * c)
        add_rot(arm_obj, "shin_L", rx=12.0 + 26.0 * max(0.0, s))
        add_rot(arm_obj, "upper_arm_R", rx=26.0)
        add_rot(arm_obj, "upper_arm_L", rx=26.0)
    elif clip in ("temporaryOrder", "independentReview", "phaseTransition"):
        # Commanding wide-stance dual-arm tribunal sweep / Captain Camera surge
        w = math.sin(math.pi * p)
        set_loc(arm_obj, "pelvis", dz=-0.06 * w)
        add_rot(arm_obj, "spine", rx=-6.0 * w if clip == "phaseTransition" else 6.0 * w, rz=12.0 * s)
        add_rot(arm_obj, "upper_arm_R", rx=-46.0 * w, ry=20.0 * w)
        add_rot(arm_obj, "upper_arm_L", rx=-46.0 * w, ry=-20.0 * w)
        add_rot(arm_obj, "forearm_R", rx=-28.0 * w)
        add_rot(arm_obj, "forearm_L", rx=-28.0 * w)
        add_rot(arm_obj, "thigh_R", rx=-10.0 * w)
        add_rot(arm_obj, "shin_R", rx=20.0 * w)
        add_rot(arm_obj, "thigh_L", rx=-10.0 * w)
        add_rot(arm_obj, "shin_L", rx=20.0 * w)
    elif clip == "recover":
        k = 1.0 - idx / float(n)
        set_loc(arm_obj, "pelvis", dz=-0.06 * k)
        add_rot(arm_obj, "spine", rx=10.0 * k)
    elif clip in ("hurt", "stagger"):
        k = [1.0, 0.72, 0.28][idx]
        set_loc(arm_obj, "pelvis", dy=0.05 * k, dz=-0.05 * k)
        add_rot(arm_obj, "spine", rx=-14.0 * k)
        add_rot(arm_obj, "chest", rx=-10.0 * k, rz=10.0 * k)
        add_rot(arm_obj, "upper_arm_R", rx=-12.0 * k, ry=14.0 * k)
        add_rot(arm_obj, "upper_arm_L", rx=-12.0 * k, ry=-14.0 * k)
    elif clip == "defeat":
        rrx = [0, 10, 22, 36, 44, 48][idx]
        rry = [0, 3, 5, 6, 6, 6][idx]
        add_rot(arm_obj, "root", rx=rrx, ry=rry)
        set_loc(arm_obj, "root", dy=0.34 * (idx / 5.0), dz=0.46 if idx >= 4 else 0.08 * idx)
        set_loc(arm_obj, "pelvis", dz=-0.42 * (idx / 5.0))
        add_rot(arm_obj, "thigh_R", rx=-44.0 * (idx / 5.0))
        add_rot(arm_obj, "shin_R", rx=88.0 * (idx / 5.0))
        add_rot(arm_obj, "thigh_L", rx=-40.0 * (idx / 5.0))
        add_rot(arm_obj, "shin_L", rx=82.0 * (idx / 5.0))
        add_rot(arm_obj, "upper_arm_R", rx=-34.0 * (idx / 5.0))
        add_rot(arm_obj, "upper_arm_L", rx=-30.0 * (idx / 5.0))

    if not (clip == "idle" and idx == 0):
        ground_armature(arm_obj)
    else:
        bpy.context.view_layer.update()


def main() -> None:
    args = parse_args()
    blend = ENEMIES_DIR / args.actor / f"{args.actor}_master.blend"
    bpy.ops.wm.open_mainfile(filepath=str(blend))
    set_camera_and_lighting(args.facing)
    scene = bpy.context.scene
    arm_obj = bpy.data.objects["EnemyRig"]
    if args.mode == "single":
        assert args.output is not None
        clip_map = dict(CLIPS[args.actor])
        frame_count = clip_map[args.clip]
        apply_pose(arm_obj, args.clip, args.frame - 1, frame_count)
        with tempfile.TemporaryDirectory() as tmp:
            raw = Path(tmp) / "raw.png"
            scene.render.filepath = str(raw)
            bpy.ops.render.render(write_still=True)
            args.output.parent.mkdir(parents=True, exist_ok=True)
            subprocess.run(["python3", str(POSTPASS_SCRIPT), str(raw), str(args.output)], check=True)
        return

    assert args.out_dir is not None
    args.out_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        raw_dir = Path(tmp) / "raw"
        raw_dir.mkdir(parents=True, exist_ok=True)
        for clip_name, frame_count in CLIPS[args.actor]:
            for idx in range(frame_count):
                apply_pose(arm_obj, clip_name, idx, frame_count)
                fname = f"actor_{args.actor}_{clip_name}_{args.facing}_{idx + 1:02d}@4x.png"
                scene.render.filepath = str(raw_dir / fname)
                bpy.ops.render.render(write_still=True)
        subprocess.run(["python3", str(POSTPASS_SCRIPT), "--batch", str(raw_dir), str(args.out_dir)], check=True)


if __name__ == "__main__":
    main()
