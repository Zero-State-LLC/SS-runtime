#!/usr/bin/env python3
"""Deterministic Blender 4.2.5 LTS renderer for all 5 Standard Enemy families (520 frames total, D-131).

Usage:
  ~/tools/blender-4.2/blender --background --factory-startup --python-exit-code 1 \
    --python art/enemies/render_enemy.py -- --actor autonomousInformant --facing s --out-dir art/enemies/autonomousInformant/candidates/family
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

ENEMIES_DIR = Path(__file__).resolve().parent
POSTPASS_SCRIPT = ENEMIES_DIR / "postpass.py"

ACTOR_CLIPS: dict[str, list[tuple[str, int]]] = {
    "autonomousInformant": [("idle", 4), ("pursuit", 8), ("pursuitCommit", 2), ("hurt", 3), ("defeat", 6)],
    "cableCarCorrelator": [("idle", 4), ("move", 8), ("charge", 3), ("chargeCommit", 2), ("recover", 3), ("hurt", 3), ("defeat", 6)],
    "fogAnalyticsCloud": [("idle", 4), ("move", 8), ("pulse", 3), ("pulseCommit", 2), ("hurt", 3), ("defeat", 6)],
    "sutroSignalWitch": [("idle", 4), ("move", 8), ("cast", 3), ("castCommit", 2), ("hurt", 3), ("defeat", 6)],
    "victorianVendor": [("idle", 4), ("move", 8), ("throw", 3), ("throwCommit", 2), ("hurt", 3), ("defeat", 6)],
}

ACTOR_RIG_TYPE: dict[str, str] = {
    "autonomousInformant": "biped_mech",
    "cableCarCorrelator": "biped_mech",
    "fogAnalyticsCloud": "hover_rig",
    "sutroSignalWitch": "humanoid",
    "victorianVendor": "humanoid",
}

FACING_AZIMUTHS: dict[str, float] = {"s": 0.0, "e": -90.0, "n": 180.0, "w": 90.0}
BASE_LIGHT_ROTATIONS: dict[str, tuple[float, float, float]] = {
    "CivicKeySun": (math.radians(42.0), math.radians(-15.0), math.radians(-32.0)),
    "CivicRimSun": (math.radians(55.0), math.radians(20.0), math.radians(145.0)),
}


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--actor", choices=list(ACTOR_CLIPS.keys()), required=True)
    p.add_argument("--facing", choices=["n", "e", "s", "w"], default="s")
    p.add_argument("--mode", choices=["family", "single"], default="family")
    p.add_argument("--clip", type=str, default="idle")
    p.add_argument("--frame", type=int, default=1)
    p.add_argument("--output", type=Path)
    p.add_argument("--out-dir", type=Path)
    return p.parse_args(argv)


def set_camera_and_lighting(facing: str) -> None:
    cam_obj = bpy.data.objects["SpriteCam"]
    ortho_scale = cam_obj.data.ortho_scale
    z_look = (0.375 * ortho_scale) / math.cos(math.radians(45.0))
    dist = 8.0
    rad = math.radians(FACING_AZIMUTHS[facing])
    cam_obj.location = (math.sin(rad) * dist, -math.cos(rad) * dist, z_look + dist)
    direction = mathutils.Vector((0.0, 0.0, z_look)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    for lname, (rx, ry, rz) in BASE_LIGHT_ROTATIONS.items():
        if lname in bpy.data.objects:
            bpy.data.objects[lname].rotation_euler = (rx, ry, rz + rad)


def reset_pose(arm_obj: bpy.types.Object, actor: str) -> None:
    for pb in arm_obj.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = (0.0, 0.0, 0.0)
    if actor == "victorianVendor":
        # Tuck arms cleanly downward close to the coat flanks (right arm -X rotates toward +X via -ry, left +X via +ry).
        add_world_rot(arm_obj, "upper_arm_R", rx=6.0, ry=-26.0, rz=-4.0)
        add_world_rot(arm_obj, "forearm_R", rx=-16.0)
        add_world_rot(arm_obj, "upper_arm_L", rx=6.0, ry=26.0, rz=4.0)
        add_world_rot(arm_obj, "forearm_L", rx=-16.0)
    elif actor == "sutroSignalWitch":
        add_world_rot(arm_obj, "upper_arm_R", rx=-4.0, ry=-6.0)
        add_world_rot(arm_obj, "forearm_R", rx=-14.0)
        add_world_rot(arm_obj, "upper_arm_L", rx=4.0, ry=8.0)
        add_world_rot(arm_obj, "forearm_L", rx=-14.0)


def add_world_rot(arm_obj: bpy.types.Object, bname: str, rx=0.0, ry=0.0, rz=0.0) -> None:
    if bname not in arm_obj.pose.bones:
        return
    pb = arm_obj.pose.bones[bname]
    r_rest = pb.bone.matrix_local.to_3x3()
    r_world = mathutils.Euler((math.radians(rx), math.radians(ry), math.radians(rz)), "XYZ").to_matrix()
    pb.rotation_euler = (pb.rotation_euler.to_matrix() @ (r_rest.transposed() @ r_world @ r_rest)).to_euler("XYZ")


def set_world_loc(arm_obj: bpy.types.Object, bname: str, dx=0.0, dy=0.0, dz=0.0) -> None:
    if bname not in arm_obj.pose.bones:
        return
    pb = arm_obj.pose.bones[bname]
    pb.location = pb.bone.matrix_local.to_3x3().transposed() @ mathutils.Vector((dx, dy, dz))


def ground_armature(arm_obj: bpy.types.Object, rig_type: str) -> None:
    if rig_type == "hover_rig":
        bpy.context.view_layer.update()
        return
    bpy.context.view_layer.update()
    probes = [b for b in ("shin_R", "shin_L", "chassis", "head", "forearm_R", "forearm_L") if b in arm_obj.pose.bones]
    min_z = min(min((arm_obj.matrix_world @ arm_obj.pose.bones[b].head).z, (arm_obj.matrix_world @ arm_obj.pose.bones[b].tail).z) for b in probes)
    sole_z = min_z - 0.05
    if sole_z < 0.0:
        pb = arm_obj.pose.bones["root"]
        r_rest = pb.bone.matrix_local.to_3x3()
        w = r_rest @ pb.location
        w.z += -sole_z
        pb.location = r_rest.transposed() @ w
        bpy.context.view_layer.update()


def pose_biped_mech(arm_obj: bpy.types.Object, clip: str, idx: int, n: int) -> None:
    t = idx / float(n)
    a = 2.0 * math.pi * t
    c, s = math.cos(a), math.sin(a)
    if clip == "idle":
        if idx == 0:
            return
        set_world_loc(arm_obj, "chassis", dz=-0.025 * abs(s))
        add_world_rot(arm_obj, "chassis", rx=2.5 * s, rz=4.0 * c)
    elif clip in ("move", "pursuit"):
        amp = 16.0 if clip == "move" else 19.0
        add_world_rot(arm_obj, "thigh_R", rx=-amp * c)
        add_world_rot(arm_obj, "shin_R", rx=8.0 + 24.0 * max(0.0, -s))
        add_world_rot(arm_obj, "thigh_L", rx=amp * c)
        add_world_rot(arm_obj, "shin_L", rx=8.0 + 24.0 * max(0.0, s))
        set_world_loc(arm_obj, "chassis", dy=-0.02, dz=-0.025 + 0.03 * abs(s))
        add_world_rot(arm_obj, "chassis", rx=8.0 if clip == "pursuit" else 5.0, ry=3.5 * s, rz=6.0 * c)
    elif clip == "charge":
        p = (idx + 1) / float(n)
        set_world_loc(arm_obj, "chassis", dy=0.08 * p, dz=-0.14 * p)
        add_world_rot(arm_obj, "chassis", rx=-18.0 * p)
        add_world_rot(arm_obj, "thigh_R", rx=-26.0 * p)
        add_world_rot(arm_obj, "shin_R", rx=42.0 * p)
        add_world_rot(arm_obj, "thigh_L", rx=-26.0 * p)
        add_world_rot(arm_obj, "shin_L", rx=42.0 * p)
    elif clip in ("chargeCommit", "pursuitCommit"):
        p = 1.0 if idx == 0 else 0.75
        set_world_loc(arm_obj, "chassis", dy=-0.10 * p, dz=-0.08 * p)
        add_world_rot(arm_obj, "chassis", rx=26.0 * p)
        add_world_rot(arm_obj, "thigh_R", rx=-22.0 * p)
        add_world_rot(arm_obj, "thigh_L", rx=20.0 * p)
        add_world_rot(arm_obj, "shin_L", rx=32.0 * p)
    elif clip == "recover":
        p = 1.0 - idx / float(n)
        set_world_loc(arm_obj, "chassis", dz=-0.07 * p)
        add_world_rot(arm_obj, "chassis", rx=14.0 * p)
    elif clip == "hurt":
        k = [1.0, 0.75, 0.3][idx]
        set_world_loc(arm_obj, "chassis", dy=0.0, dz=0.02 * k)
        add_world_rot(arm_obj, "chassis", rx=-16.0 * k, rz=14.0 * k)
    elif clip == "defeat":
        rrx = [0, 12, 24, 36, 44, 48][idx]
        rry = [0, 3, 6, 8, 10, 12][idx]
        add_world_rot(arm_obj, "root", rx=rrx, ry=rry)
        set_world_loc(arm_obj, "root", dy=0.34 * (idx / 5.0), dz=0.28 if idx >= 4 else 0.06 * idx)
        add_world_rot(arm_obj, "thigh_R", rx=-28.0 * (idx / 5.0))
        add_world_rot(arm_obj, "shin_R", rx=56.0 * (idx / 5.0))
        add_world_rot(arm_obj, "thigh_L", rx=-24.0 * (idx / 5.0))
        add_world_rot(arm_obj, "shin_L", rx=48.0 * (idx / 5.0))


def pose_hover_rig(arm_obj: bpy.types.Object, clip: str, idx: int, n: int) -> None:
    t = idx / float(n)
    a = 2.0 * math.pi * t
    c, s = math.cos(a), math.sin(a)
    if clip == "idle":
        set_world_loc(arm_obj, "core", dz=0.045 * s)
        add_world_rot(arm_obj, "anemometer", rz=90.0 * idx)
        add_world_rot(arm_obj, "plumb_bob", ry=4.0 * c)
    elif clip == "move":
        set_world_loc(arm_obj, "core", dy=-0.03, dz=0.055 * s)
        add_world_rot(arm_obj, "core", rx=9.0 + 3.0 * c, ry=4.0 * s)
        add_world_rot(arm_obj, "anemometer", rz=45.0 * idx)
        add_world_rot(arm_obj, "plumb_bob", rx=-10.0)
    elif clip == "pulse":
        # Symmetric uniform omnidirectional atmospheric swell (keep buoy facing camera, gentle anemometer shudder only).
        p = (idx + 1) / float(n)
        sc = 1.0 + 0.14 * p
        set_world_loc(arm_obj, "core", dz=0.07 * p)
        arm_obj.pose.bones["core"].scale = (sc, sc, sc)
        add_world_rot(arm_obj, "anemometer", rz=14.0 * p)
    elif clip == "pulseCommit":
        sc = 1.22 if idx == 0 else 0.94
        arm_obj.pose.bones["core"].scale = (sc, sc, sc)
        set_world_loc(arm_obj, "core", dz=0.05 if idx == 0 else -0.02)
        add_world_rot(arm_obj, "anemometer", rz=-16.0 if idx == 0 else 8.0)
    elif clip == "hurt":
        k = [1.0, 0.7, 0.25][idx]
        set_world_loc(arm_obj, "core", dy=0.06 * k, dz=-0.05 * k)
        add_world_rot(arm_obj, "core", rx=-16.0 * k, ry=12.0 * k)
    elif clip == "defeat":
        # Drop cloud pod cleanly onto the street shadow while retracting plumb bob so bottom never clips!
        p = idx / 5.0
        set_world_loc(arm_obj, "core", dz=-0.52 * p)
        add_world_rot(arm_obj, "core", rx=22.0 * p, ry=10.0 * p)
        arm_obj.pose.bones["core"].scale = (1.0 + 0.08 * p, 1.0 - 0.26 * p, 1.0 + 0.08 * p)
        set_world_loc(arm_obj, "plumb_bob", dz=0.42 * p)
        s_pb = max(0.35, 1.0 - 0.55 * p)
        arm_obj.pose.bones["plumb_bob"].scale = (s_pb, s_pb, s_pb)


def pose_humanoid(arm_obj: bpy.types.Object, actor: str, clip: str, idx: int, n: int) -> None:
    t = idx / float(n)
    a = 2.0 * math.pi * t
    c, s = math.cos(a), math.sin(a)
    if clip == "idle":
        if idx == 0:
            return
        set_world_loc(arm_obj, "pelvis", dz=-0.012 * abs(s))
        add_world_rot(arm_obj, "chest", rx=2.2 * s, rz=3.0 * c)
        add_world_rot(arm_obj, "head", rx=-2.0 * s, rz=-3.0 * c)
    elif clip == "move":
        add_world_rot(arm_obj, "thigh_R", rx=-15.0 * c)
        add_world_rot(arm_obj, "shin_R", rx=10.0 + 30.0 * max(0.0, -s))
        add_world_rot(arm_obj, "thigh_L", rx=15.0 * c)
        add_world_rot(arm_obj, "shin_L", rx=10.0 + 30.0 * max(0.0, s))
        set_world_loc(arm_obj, "pelvis", dy=-0.02, dz=-0.02 + 0.025 * abs(s))
        add_world_rot(arm_obj, "spine", rx=6.0, rz=-4.0 * c)
        add_world_rot(arm_obj, "chest", rx=3.0, rz=-7.0 * c)
        add_world_rot(arm_obj, "head", rx=-7.0, rz=4.0 * c)
        add_world_rot(arm_obj, "upper_arm_R", rx=20.0 * c)
        add_world_rot(arm_obj, "upper_arm_L", rx=-20.0 * c)
        add_world_rot(arm_obj, "forearm_R", rx=-20.0)
        add_world_rot(arm_obj, "forearm_L", rx=-20.0)
    elif clip == "cast":
        # Sutro Signal Witch: clean forward-upward dish aim within poncho skinning bounds (no sleeve/poncho collapse).
        p = (idx + 1) / float(n)
        set_world_loc(arm_obj, "pelvis", dz=-0.04 * p)
        add_world_rot(arm_obj, "spine", rx=-10.0 * p, rz=-14.0 * p)
        add_world_rot(arm_obj, "chest", rx=-6.0 * p, rz=-8.0 * p)
        add_world_rot(arm_obj, "head", rx=6.0 * p, rz=12.0 * p)
        add_world_rot(arm_obj, "upper_arm_R", rx=-46.0 * p, ry=-4.0 * p)
        add_world_rot(arm_obj, "forearm_R", rx=-22.0 * p)
        add_world_rot(arm_obj, "upper_arm_L", rx=-24.0 * p, ry=6.0 * p)
        add_world_rot(arm_obj, "forearm_L", rx=-18.0 * p)
    elif clip == "castCommit":
        p = 1.0 if idx == 0 else 0.65
        set_world_loc(arm_obj, "pelvis", dy=-0.04 * p, dz=-0.06 * p)
        add_world_rot(arm_obj, "spine", rx=16.0 * p, rz=16.0 * p)
        add_world_rot(arm_obj, "chest", rx=8.0 * p, rz=10.0 * p)
        add_world_rot(arm_obj, "upper_arm_R", rx=-50.0 * p, ry=-4.0 * p)
        add_world_rot(arm_obj, "forearm_R", rx=-12.0 * p)
        add_world_rot(arm_obj, "upper_arm_L", rx=-20.0 * p, ry=6.0 * p)
        add_world_rot(arm_obj, "forearm_L", rx=-14.0 * p)
    elif clip == "throw":
        # Victorian Vendor: clean athletic shoulder wind-up inside natural front/back pitch envelope.
        p = (idx + 1) / float(n)
        set_world_loc(arm_obj, "pelvis", dy=0.03 * p, dz=-0.05 * p)
        add_world_rot(arm_obj, "spine", rx=-6.0 * p, rz=-20.0 * p)
        add_world_rot(arm_obj, "chest", rx=-4.0 * p, rz=-12.0 * p)
        add_world_rot(arm_obj, "head", rz=20.0 * p)
        add_world_rot(arm_obj, "upper_arm_R", rx=32.0 * p, ry=-6.0 * p)
        add_world_rot(arm_obj, "forearm_R", rx=-32.0 * p)
        add_world_rot(arm_obj, "upper_arm_L", rx=-26.0 * p, ry=6.0 * p)
        add_world_rot(arm_obj, "forearm_L", rx=-16.0 * p)
        add_world_rot(arm_obj, "thigh_R", rx=-12.0 * p)
        add_world_rot(arm_obj, "shin_R", rx=22.0 * p)
    elif clip == "throwCommit":
        # Victorian Vendor: crisp forward whip follow-through (zero airplane T-pose!).
        p = 1.0 if idx == 0 else 0.65
        set_world_loc(arm_obj, "pelvis", dy=-0.04 * p, dz=-0.05 * p)
        add_world_rot(arm_obj, "spine", rx=16.0 * p, rz=22.0 * p)
        add_world_rot(arm_obj, "chest", rx=6.0 * p, rz=14.0 * p)
        add_world_rot(arm_obj, "head", rx=-10.0 * p, rz=-18.0 * p)
        add_world_rot(arm_obj, "upper_arm_R", rx=-44.0 * p, ry=-6.0 * p)
        add_world_rot(arm_obj, "forearm_R", rx=-12.0 * p)
        add_world_rot(arm_obj, "upper_arm_L", rx=14.0 * p, ry=8.0 * p)
        add_world_rot(arm_obj, "forearm_L", rx=-18.0 * p)
    elif clip == "hurt":
        k = [1.0, 0.7, 0.25][idx]
        set_world_loc(arm_obj, "pelvis", dy=0.04 * k, dz=-0.04 * k)
        add_world_rot(arm_obj, "spine", rx=-14.0 * k)
        add_world_rot(arm_obj, "chest", rx=-10.0 * k, rz=10.0 * k)
        add_world_rot(arm_obj, "upper_arm_R", rx=-12.0 * k, ry=14.0 * k)
        add_world_rot(arm_obj, "upper_arm_L", rx=-12.0 * k, ry=-14.0 * k)
    elif clip == "defeat":
        rrx = [0, 10, 22, 36, 44, 48][idx]
        rry = [0, 3, 5, 6, 6, 6][idx]
        add_world_rot(arm_obj, "root", rx=rrx, ry=rry)
        set_world_loc(arm_obj, "root", dy=0.30 * (idx / 5.0), dz=0.40 if idx >= 4 else 0.06 * idx)
        set_world_loc(arm_obj, "pelvis", dz=-0.38 * (idx / 5.0))
        add_world_rot(arm_obj, "thigh_R", rx=-44.0 * (idx / 5.0))
        add_world_rot(arm_obj, "shin_R", rx=88.0 * (idx / 5.0))
        add_world_rot(arm_obj, "thigh_L", rx=-40.0 * (idx / 5.0))
        add_world_rot(arm_obj, "shin_L", rx=82.0 * (idx / 5.0))
        add_world_rot(arm_obj, "upper_arm_R", rx=-38.0 * (idx / 5.0))
        add_world_rot(arm_obj, "upper_arm_L", rx=-32.0 * (idx / 5.0))


def apply_pose(arm_obj: bpy.types.Object, actor: str, clip: str, idx: int, n: int) -> None:
    reset_pose(arm_obj, actor)
    rig_type = ACTOR_RIG_TYPE[actor]
    if rig_type == "biped_mech":
        pose_biped_mech(arm_obj, clip, idx, n)
    elif rig_type == "hover_rig":
        pose_hover_rig(arm_obj, clip, idx, n)
    else:
        pose_humanoid(arm_obj, actor, clip, idx, n)
    if not (clip == "idle" and idx == 0):
        ground_armature(arm_obj, rig_type)
    else:
        bpy.context.view_layer.update()


def main() -> None:
    args = parse_args()
    blend = ENEMIES_DIR / args.actor / f"{args.actor}_master.blend"
    bpy.ops.wm.open_mainfile(filepath=str(blend))
    set_camera_and_lighting(args.facing)
    scene = bpy.context.scene
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 1
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = False
    scene.cycles.seed = 42
    scene.cycles.use_animated_seed = False
    if hasattr(scene.cycles, "use_light_tree"):
        scene.cycles.use_light_tree = False
    for mat in bpy.data.materials:
        if hasattr(mat, "cycles") and hasattr(mat.cycles, "emission_sampling"):
            mat.cycles.emission_sampling = "NONE"
    arm_obj = bpy.data.objects["EnemyRig"]

    if args.mode == "single":
        assert args.output is not None
        clips_map = dict(ACTOR_CLIPS[args.actor])
        apply_pose(arm_obj, args.actor, args.clip, args.frame - 1, clips_map[args.clip])
        with tempfile.TemporaryDirectory() as tmp:
            raw_path = Path(tmp) / "raw.png"
            scene.render.filepath = str(raw_path)
            bpy.ops.render.render(write_still=True)
            subprocess.run(["python3", str(POSTPASS_SCRIPT), str(raw_path), str(args.output)], check=True)
        return

    assert args.out_dir is not None
    args.out_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        raw_dir = Path(tmp) / "raw"
        raw_dir.mkdir(parents=True, exist_ok=True)
        for clip_name, frame_count in ACTOR_CLIPS[args.actor]:
            for idx in range(frame_count):
                apply_pose(arm_obj, args.actor, clip_name, idx, frame_count)
                fname = f"actor_{args.actor}_{clip_name}_{args.facing}_{idx + 1:02d}@4x.png"
                scene.render.filepath = str(raw_dir / fname)
                bpy.ops.render.render(write_still=True)
        subprocess.run(["python3", str(POSTPASS_SCRIPT), "--batch", str(raw_dir), str(args.out_dir)], check=True)


if __name__ == "__main__":
    main()
