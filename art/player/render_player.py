#!/usr/bin/env python3
"""Deterministic Blender 4.2 LTS renderer + scripted painterly-inked post-pass (D-129 / D-124).

Usage:
  Gate P single frame:
    ~/tools/blender-4.2/blender --background --factory-startup --python-exit-code 1 \
      --python art/player/render_player.py -- --mode gate-p --facing s --output /tmp/out.png

  Full facing family (51 frames across all 9 clips matching clip-metadata-002.json):
    ~/tools/blender-4.2/blender --background --factory-startup --python-exit-code 1 \
      --python art/player/render_player.py -- --mode family --facing s --out-dir art/player/candidates/family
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

# Canonical clip-metadata-002.json Player clip frame counts (51 frames/facing x 4 facings = 204 frames).
PLAYER_CLIPS: list[tuple[str, int]] = [
    ("idle", 4),
    ("move", 16),
    ("settle", 4),
    ("dodge", 4),
    ("recover", 2),
    ("hurt", 3),
    ("defeat", 6),
    ("extraction", 8),
    ("complete", 4),
]

# Screen-space facing azimuths for character facing -Y (Right = -X satchel/bracer, Left = +X knee pad):
# s (0 deg):   camera at (0, -d)  -> front faces camera (screen-down)
# e (-90 deg): camera at (-d, 0)  -> front points screen-right (shows character's Right: satchel + Civic Pulse)
# n (180 deg): camera at (0, +d)  -> back faces camera (front points screen-up)
# w (+90 deg): camera at (+d, 0)  -> front points screen-left (shows character's Left: knee pad + pouches)
FACING_AZIMUTHS: dict[str, float] = {
    "s": 0.0,
    "e": -90.0,
    "n": 180.0,
    "w": 90.0,
}

# Base light Euler rotations from build_master.py (locked to screen-space upper-left across all 4 facings).
BASE_LIGHT_ROTATIONS: dict[str, tuple[float, float, float]] = {
    "CivicKeySun": (math.radians(42.0), math.radians(-15.0), math.radians(-32.0)),
    "CivicRimSun": (math.radians(55.0), math.radians(20.0), math.radians(145.0)),
}

# Relaxed natural courier arm base offsets (tucked snugly downward toward coat flanks, zero A-pose wings).
GATE_P_RELAXED_ARMS: dict[str, tuple[float, float, float]] = {
    "upper_arm_R": (math.radians(8), math.radians(-12), math.radians(-36)),
    "forearm_R": (math.radians(22), 0.0, math.radians(10)),
    "upper_arm_L": (math.radians(8), math.radians(12), math.radians(36)),
    "forearm_L": (math.radians(22), 0.0, math.radians(-10)),
}


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--mode", choices=["gate-p", "family"], default="gate-p")
    p.add_argument("--facing", choices=["s", "e", "n", "w"], default="s")
    p.add_argument("--output", type=Path)
    p.add_argument("--out-dir", type=Path)
    p.add_argument("--clips", type=str, default="", help="Optional comma-separated subset of clips")
    return p.parse_args(argv)


def set_camera_and_lighting_for_facing(facing: str) -> None:
    cam_obj = bpy.data.objects["SpriteCam"]
    ortho_scale = cam_obj.data.ortho_scale
    z_look = (0.375 * ortho_scale) / math.cos(math.radians(45.0))
    dist = 8.0
    rad = math.radians(FACING_AZIMUTHS[facing])
    x = math.sin(rad) * dist
    y = -math.cos(rad) * dist
    cam_obj.location = (x, y, z_look + dist)
    direction = mathutils.Vector((0.0, 0.0, z_look)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

    # Orbit key & rim suns with camera azimuth so upper-left Civic Seam lighting stays consistent across N/E/S/W.
    # For facing == "s" (rad == 0.0), rotations are bit-identical to build_master.py.
    for lname, (rx, ry, rz) in BASE_LIGHT_ROTATIONS.items():
        if lname in bpy.data.objects:
            bpy.data.objects[lname].rotation_euler = (rx, ry, rz + rad)


def reset_pose(arm_obj: bpy.types.Object) -> None:
    """Reset all pose bones to rest, then apply approved Gate P relaxed-arm base."""
    for pb in arm_obj.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = (0.0, 0.0, 0.0)
    for bname, euler in GATE_P_RELAXED_ARMS.items():
        if bname in arm_obj.pose.bones:
            arm_obj.pose.bones[bname].rotation_euler = euler
    set_civic_pulse_emission(1.4)


def set_civic_pulse_emission(strength: float) -> None:
    mat = bpy.data.materials.get("CivicPulseAmber")
    if mat and mat.use_nodes:
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf and "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = strength


def add_world_rot(arm_obj: bpy.types.Object, bone_name: str, rx_deg: float = 0.0, ry_deg: float = 0.0, rz_deg: float = 0.0) -> None:
    """Compose an armature-world-axis Euler delta (degrees) onto a pose bone cleanly.

    World axes (character faces -Y, Left = +X, Right = -X, Up = +Z):
      +rx: upward torso leans FORWARD (-Y); downward limb swings BACK (+Y)
      -rx: upward torso leans BACK (+Y);    downward limb swings FORWARD (-Y)
      +ry: upward torso tilts LEFT (+X);    downward limb swings RIGHT (-X)
      +rz: rotates front (-Y) toward LEFT (+X) (CCW from above)
    """
    pb = arm_obj.pose.bones[bone_name]
    r_rest = pb.bone.matrix_local.to_3x3()
    r_world = mathutils.Euler(
        (math.radians(rx_deg), math.radians(ry_deg), math.radians(rz_deg)), "XYZ"
    ).to_matrix()
    r_delta_local = r_rest.transposed() @ r_world @ r_rest
    r_cur = pb.rotation_euler.to_matrix()
    pb.rotation_euler = (r_cur @ r_delta_local).to_euler("XYZ")


def set_world_loc(arm_obj: bpy.types.Object, bone_name: str, dx: float = 0.0, dy: float = 0.0, dz: float = 0.0) -> None:
    """Set pose bone translation in armature-world meters (X=Left, Y=Back, Z=Up)."""
    pb = arm_obj.pose.bones[bone_name]
    r_rest = pb.bone.matrix_local.to_3x3()
    pb.location = r_rest.transposed() @ mathutils.Vector((dx, dy, dz))


def apply_move_pose(arm_obj: bpy.types.Object, phase: float, intensity: float = 1.0) -> None:
    """Biomechanical two-step urgent urban stride (phase in [0, 1), intensity in [0, 1])."""
    a = 2.0 * math.pi * phase
    c = math.cos(a)
    s = math.sin(a)

    # Legs: right leg forward at phase=0, left leg forward at phase=0.5.
    thigh_r = -15.5 * c * intensity
    thigh_l = 15.5 * c * intensity

    # Knee bends on swing (passing) and slightly on push-off so trailing foot clears ground cleanly.
    swing_r = max(0.0, -s)
    swing_l = max(0.0, s)
    shin_r = (10.0 + 34.0 * swing_r + 12.0 * max(0.0, -c)) * intensity
    shin_l = (10.0 + 34.0 * swing_l + 12.0 * max(0.0, c)) * intensity

    # Foot pitch counters shin slightly for grounded heel-strike & toe-off.
    foot_r = (-9.0 * c - 10.0 * swing_r) * intensity
    foot_l = (9.0 * c - 10.0 * swing_l) * intensity

    add_world_rot(arm_obj, "thigh_R", rx_deg=thigh_r)
    add_world_rot(arm_obj, "shin_R", rx_deg=shin_r)
    add_world_rot(arm_obj, "foot_R", rx_deg=foot_r)

    add_world_rot(arm_obj, "thigh_L", rx_deg=thigh_l)
    add_world_rot(arm_obj, "shin_L", rx_deg=shin_l)
    add_world_rot(arm_obj, "foot_L", rx_deg=foot_l)

    # Pelvis bob (2 cycles per full stride: lowest at double-support contact, highest at passing).
    bob = (-0.024 + 0.028 * abs(s)) * intensity
    sway_x = 0.014 * s * intensity
    set_world_loc(arm_obj, "pelvis", dx=sway_x, dy=-0.02 * intensity, dz=bob)
    add_world_rot(arm_obj, "pelvis", ry_deg=2.5 * s * intensity, rz_deg=7.0 * c * intensity)

    # Torso forward lean + shoulder counter-rotation against hips.
    add_world_rot(arm_obj, "spine", rx_deg=7.5 * intensity, rz_deg=-4.0 * c * intensity)
    add_world_rot(arm_obj, "chest", rx_deg=3.5 * intensity, rz_deg=-8.0 * c * intensity)
    # Head stays level and forward-looking.
    add_world_rot(arm_obj, "head", rx_deg=-8.0 * intensity, rz_deg=5.0 * c * intensity)

    # Counter-swinging arms (opposite to same-side leg).
    arm_r_swing = 24.0 * c * intensity
    arm_l_swing = -24.0 * c * intensity
    add_world_rot(arm_obj, "upper_arm_R", rx_deg=arm_r_swing)
    add_world_rot(arm_obj, "upper_arm_L", rx_deg=arm_l_swing)
    # Forearm flexes naturally forward (especially on forward arm swing).
    add_world_rot(arm_obj, "forearm_R", rx_deg=(-18.0 - 16.0 * max(0.0, -c)) * intensity)
    add_world_rot(arm_obj, "forearm_L", rx_deg=(-18.0 - 16.0 * max(0.0, c)) * intensity)


def apply_clip_frame(arm_obj: bpy.types.Object, clip: str, frame_idx: int, frame_count: int) -> None:
    """Pose the 15-bone armature deterministically for (clip, frame_idx)."""
    reset_pose(arm_obj)

    if clip == "idle":
        # Frame 0 is exact Gate P neutral stance; frames 1..3 add subtle grounded breathing & weight shift.
        if frame_idx == 0:
            return
        t = frame_idx / float(frame_count)
        breath = math.sin(2.0 * math.pi * t)
        shift = math.sin(2.0 * math.pi * t - 0.5)
        set_world_loc(arm_obj, "pelvis", dx=0.006 * shift, dz=-0.012 * abs(breath))
        add_world_rot(arm_obj, "spine", rx_deg=1.8 * breath)
        add_world_rot(arm_obj, "chest", rx_deg=2.2 * breath, rz_deg=2.0 * shift)
        add_world_rot(arm_obj, "head", rx_deg=-1.8 * breath, rz_deg=-2.5 * shift)
        add_world_rot(arm_obj, "upper_arm_R", rx_deg=2.5 * breath, ry_deg=1.5 * breath)
        add_world_rot(arm_obj, "upper_arm_L", rx_deg=2.5 * breath, ry_deg=-1.5 * breath)
        add_world_rot(arm_obj, "thigh_R", rx_deg=-2.5 * abs(breath))
        add_world_rot(arm_obj, "shin_R", rx_deg=5.0 * abs(breath))
        add_world_rot(arm_obj, "thigh_L", rx_deg=-2.5 * abs(breath))
        add_world_rot(arm_obj, "shin_L", rx_deg=5.0 * abs(breath))
        return

    if clip == "move":
        apply_move_pose(arm_obj, frame_idx / float(frame_count), intensity=1.0)
        return

    if clip == "settle":
        # 0.375s walk-to-idle deceleration settling cleanly to neutral stance.
        phases = [0.06, 0.14, 0.22, 0.25]
        intensities = [0.72, 0.42, 0.18, 0.05]
        apply_move_pose(arm_obj, phases[frame_idx], intensity=intensities[frame_idx])
        return

    if clip == "dodge":
        # 4-frame low forward evasive dash (0.25s) with clean frame margins across all 4 facings.
        configs = [
            # (dz, dy, spine_x, chest_x, head_x, thigh_r, shin_r, thigh_l, shin_l, arm_x)
            (-0.10, -0.02, 16.0, 5.0, -14.0, -22.0, 34.0, 12.0, 34.0, 24.0),
            (-0.14, -0.02, 22.0, 6.0, -20.0, -26.0, 44.0, 16.0, 48.0, 34.0),
            (-0.12, -0.02, 19.0, 5.0, -18.0, -23.0, 40.0, 14.0, 42.0, 28.0),
            (-0.08, -0.01, 13.0, 4.0, -12.0, -18.0, 30.0, 8.0, 24.0, 16.0),
        ]
        dz, dy, spx, chx, hdx, tr, sr, tl, sl, armx = configs[frame_idx]
        set_world_loc(arm_obj, "pelvis", dy=dy, dz=dz)
        add_world_rot(arm_obj, "spine", rx_deg=spx)
        add_world_rot(arm_obj, "chest", rx_deg=chx)
        add_world_rot(arm_obj, "head", rx_deg=hdx)
        add_world_rot(arm_obj, "thigh_R", rx_deg=tr)
        add_world_rot(arm_obj, "shin_R", rx_deg=sr)
        add_world_rot(arm_obj, "thigh_L", rx_deg=tl)
        add_world_rot(arm_obj, "shin_L", rx_deg=sl)
        add_world_rot(arm_obj, "upper_arm_R", rx_deg=armx)
        add_world_rot(arm_obj, "upper_arm_L", rx_deg=armx)
        add_world_rot(arm_obj, "forearm_R", rx_deg=-30.0)
        add_world_rot(arm_obj, "forearm_L", rx_deg=-30.0)
        return

    if clip == "recover":
        # 2-frame rise from dodge crouch back to neutral.
        configs = [
            (-0.08, 12.0, 4.0, -10.0, -14.0, 22.0, -10.0, 18.0, 8.0),
            (-0.03, 4.0, 2.0, -4.0, -5.0, 8.0, -4.0, 7.0, 3.0),
        ]
        dz, spx, chx, hdx, tr, sr, tl, sl, armx = configs[frame_idx]
        set_world_loc(arm_obj, "pelvis", dz=dz)
        add_world_rot(arm_obj, "spine", rx_deg=spx)
        add_world_rot(arm_obj, "chest", rx_deg=chx)
        add_world_rot(arm_obj, "head", rx_deg=hdx)
        add_world_rot(arm_obj, "thigh_R", rx_deg=tr)
        add_world_rot(arm_obj, "shin_R", rx_deg=sr)
        add_world_rot(arm_obj, "thigh_L", rx_deg=tl)
        add_world_rot(arm_obj, "shin_L", rx_deg=sl)
        add_world_rot(arm_obj, "upper_arm_R", rx_deg=armx)
        add_world_rot(arm_obj, "upper_arm_L", rx_deg=armx)
        return

    if clip == "hurt":
        # 3-frame tight asymmetric defensive flinch & stagger (replaces comical arms-up Y-pose).
        configs = [
            # (dy, dz, spine_x, chest_x, chest_z, head_x, arm_r_x, arm_r_y, fore_r_x, arm_l_x, arm_l_y, knee)
            (0.06, -0.05, 8.0, 6.0, 14.0, -10.0, -34.0, 22.0, -64.0, 18.0, -10.0, 16.0),
            (0.08, -0.08, 12.0, 8.0, 20.0, -12.0, -40.0, 26.0, -72.0, 24.0, -14.0, 24.0),
            (0.03, -0.03, 4.0, 3.0, 7.0, -4.0, -14.0, 10.0, -28.0, 8.0, -5.0, 10.0),
        ]
        dy, dz, spx, chx, chz, hdx, arx, ary, frx, alx, aly, knee = configs[frame_idx]
        set_world_loc(arm_obj, "pelvis", dy=dy, dz=dz)
        add_world_rot(arm_obj, "spine", rx_deg=spx)
        add_world_rot(arm_obj, "chest", rx_deg=chx, rz_deg=chz)
        add_world_rot(arm_obj, "head", rx_deg=hdx, rz_deg=-chz * 0.5)
        add_world_rot(arm_obj, "upper_arm_R", rx_deg=arx, ry_deg=ary)
        add_world_rot(arm_obj, "forearm_R", rx_deg=frx)
        add_world_rot(arm_obj, "upper_arm_L", rx_deg=alx, ry_deg=aly)
        add_world_rot(arm_obj, "forearm_L", rx_deg=-24.0)
        add_world_rot(arm_obj, "thigh_R", rx_deg=-knee * 0.65)
        add_world_rot(arm_obj, "shin_R", rx_deg=knee)
        add_world_rot(arm_obj, "thigh_L", rx_deg=-knee * 0.45)
        add_world_rot(arm_obj, "shin_L", rx_deg=knee * 0.85)
        return

    if clip == "defeat":
        # 6-frame compact grounded collapse staying cleanly inside 256x256 across N/E/S/W.
        configs = [
            # (root_rx, root_ry, root_dy, pelv_dz, spine_x, thigh_x, shin_x, arm_x, arm_y)
            (0.0, 0.0, 0.02, -0.08, -12.0, -12.0, 24.0, -12.0, 16.0),
            (10.0, 4.0, 0.06, -0.22, 14.0, -34.0, 64.0, -18.0, 12.0),
            (22.0, 8.0, 0.14, -0.36, 22.0, -48.0, 92.0, -28.0, 8.0),
            (40.0, 12.0, 0.22, -0.44, 20.0, -52.0, 102.0, -38.0, 10.0),
            (48.0, 6.0, 0.28, -0.44, 16.0, -52.0, 104.0, -42.0, 12.0),
            (50.0, 6.0, 0.30, -0.46, 14.0, -50.0, 104.0, -44.0, 14.0),
        ]
        rrx, rry, rdy, pdz, spx, thx, shx, armx, army = configs[frame_idx]
        add_world_rot(arm_obj, "root", rx_deg=rrx, ry_deg=rry)
        set_world_loc(arm_obj, "root", dy=rdy, dz=0.38 if frame_idx >= 4 else 0.0)
        set_world_loc(arm_obj, "pelvis", dz=pdz)
        add_world_rot(arm_obj, "spine", rx_deg=spx)
        add_world_rot(arm_obj, "head", rx_deg=spx * 0.5)
        add_world_rot(arm_obj, "thigh_R", rx_deg=thx)
        add_world_rot(arm_obj, "shin_R", rx_deg=shx)
        add_world_rot(arm_obj, "thigh_L", rx_deg=thx * 0.9)
        add_world_rot(arm_obj, "shin_L", rx_deg=shx * 0.9)
        add_world_rot(arm_obj, "upper_arm_R", rx_deg=armx, ry_deg=army)
        add_world_rot(arm_obj, "upper_arm_L", rx_deg=armx * 0.8, ry_deg=-army)
        return

    if clip == "extraction":
        # 8-frame Civic Pulse raised-forearm scan with pulsing warm amber emitter clearly visible at chest height.
        t = frame_idx / float(frame_count)
        pulse = math.sin(math.pi * t)  # 0 -> 1 -> 0
        osc = math.sin(2.0 * math.pi * t)
        set_civic_pulse_emission(2.4 + 6.0 * pulse)
        set_world_loc(arm_obj, "pelvis", dz=-0.025 - 0.012 * pulse)
        add_world_rot(arm_obj, "spine", rx_deg=4.0 + 2.0 * pulse, rz_deg=-4.0 * pulse)
        add_world_rot(arm_obj, "chest", rx_deg=3.0 * pulse, rz_deg=-6.0 * pulse)
        add_world_rot(arm_obj, "head", rx_deg=6.0 + 3.0 * pulse, rz_deg=-8.0 * pulse)
        # Raise right upper arm cleanly forward & slightly inward without twisting the elbow.
        add_world_rot(arm_obj, "upper_arm_R", rx_deg=-48.0 - 12.0 * pulse, ry_deg=-8.0 - 4.0 * pulse, rz_deg=6.0 * pulse)
        add_world_rot(arm_obj, "forearm_R", rx_deg=-52.0 - 10.0 * pulse + 3.0 * osc, ry_deg=-4.0)
        # Left arm braces alertly near hip/satchel.
        add_world_rot(arm_obj, "upper_arm_L", rx_deg=8.0 + 4.0 * pulse, ry_deg=-6.0)
        add_world_rot(arm_obj, "forearm_L", rx_deg=-22.0)
        # Alert knee brace.
        add_world_rot(arm_obj, "thigh_R", rx_deg=-7.0)
        add_world_rot(arm_obj, "shin_R", rx_deg=14.0)
        add_world_rot(arm_obj, "thigh_L", rx_deg=-5.0)
        add_world_rot(arm_obj, "shin_L", rx_deg=10.0)
        return

    if clip == "complete":
        # 4-frame resolved post-extraction stand-tall transition.
        configs = [
            # (dz, spine_x, head_x, head_z, arm_r_x, forearm_r_x, emit)
            (-0.02, 2.0, 2.0, -4.0, -24.0, -24.0, 2.8),
            (0.005, -2.0, -3.0, -2.0, -10.0, -10.0, 2.0),
            (0.012, -4.0, -5.0, 2.0, -3.0, -4.0, 1.6),
            (0.006, -2.0, -2.0, 0.0, -1.0, -1.0, 1.4),
        ]
        dz, spx, hdx, hdz, arx, frx, emit = configs[frame_idx]
        set_civic_pulse_emission(emit)
        set_world_loc(arm_obj, "pelvis", dz=dz)
        add_world_rot(arm_obj, "spine", rx_deg=spx)
        add_world_rot(arm_obj, "chest", rx_deg=spx * 0.5)
        add_world_rot(arm_obj, "head", rx_deg=hdx, rz_deg=hdz)
        add_world_rot(arm_obj, "upper_arm_R", rx_deg=arx)
        add_world_rot(arm_obj, "forearm_R", rx_deg=frx)
        return

    raise ValueError(f"Unknown clip: {clip}")


def ground_armature_to_pavement(arm_obj: bpy.types.Object) -> None:
    """Keep lowest deformed extremity >= Z=0 pavement plane so boots/knees never sink underground."""
    bpy.context.view_layer.update()
    probe_bones = ("foot_R", "foot_L", "shin_R", "shin_L", "forearm_R", "forearm_L", "head")
    min_z = min(
        min((arm_obj.matrix_world @ arm_obj.pose.bones[b].head).z, (arm_obj.matrix_world @ arm_obj.pose.bones[b].tail).z)
        for b in probe_bones
        if b in arm_obj.pose.bones
    )
    # Boot soles extend ~0.035m below foot bone tail.
    sole_z = min_z - 0.035
    if sole_z < 0.0:
        pb = arm_obj.pose.bones["root"]
        r_rest = pb.bone.matrix_local.to_3x3()
        cur_world = r_rest @ pb.location
        cur_world.z += -sole_z
        pb.location = r_rest.transposed() @ cur_world
        bpy.context.view_layer.update()


def apply_scripted_painterly_ink_postpass(raw_png: Path, final_png: Path) -> None:
    subprocess.run(
        ["python3", str(POSTPASS_SCRIPT), str(raw_png), str(final_png)],
        check=True,
    )


def apply_batch_postpass(raw_dir: Path, final_dir: Path) -> None:
    subprocess.run(
        ["python3", str(POSTPASS_SCRIPT), "--batch", str(raw_dir), str(final_dir)],
        check=True,
    )


def main() -> None:
    args = parse_args()
    bpy.ops.wm.open_mainfile(filepath=str(MASTER_BLEND))
    set_camera_and_lighting_for_facing(args.facing)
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

    # Tighten CivicPulseHousing fit on the right wrist so zero grey corner pokes out above the sleeve cuff.
    housing = bpy.data.objects.get("CivicPulseHousing")
    if housing is not None:
        housing.scale = (housing.scale.x * 0.76, housing.scale.y * 0.76, housing.scale.z * 0.84)
    # Enhance rim separation so Player shoulders & ochre gear read cleanly in grayscale and 50% scale (P2).
    rim = bpy.data.objects.get("CivicRimSun")
    if rim is not None and rim.type == "LIGHT":
        rim.data.energy = 1.25
        rim.data.color = (0.98, 0.94, 0.84)
    key = bpy.data.objects.get("CivicKeySun")
    if key is not None and key.type == "LIGHT":
        key.data.energy = 2.85

    arm_obj = bpy.data.objects["PlayerRig"]
    if args.mode == "gate-p":
        assert args.output is not None, "--output is required for --mode gate-p"
        reset_pose(arm_obj)
        bpy.context.view_layer.update()
        with tempfile.TemporaryDirectory() as tmp:
            raw_path = Path(tmp) / "raw.png"
            scene.render.filepath = str(raw_path)
            bpy.ops.render.render(write_still=True)
            apply_scripted_painterly_ink_postpass(raw_path, args.output)
        return

    assert args.out_dir is not None, "--out-dir is required for --mode family"
    args.out_dir.mkdir(parents=True, exist_ok=True)
    selected = {c.strip() for c in args.clips.split(",") if c.strip()} if args.clips else None

    with tempfile.TemporaryDirectory() as tmp:
        raw_dir = Path(tmp) / "raw"
        raw_dir.mkdir(parents=True, exist_ok=True)
        for clip_name, frame_count in PLAYER_CLIPS:
            if selected and clip_name not in selected:
                continue
            for idx in range(frame_count):
                apply_clip_frame(arm_obj, clip_name, idx, frame_count)
                if not (clip_name == "idle" and idx == 0):
                    ground_armature_to_pavement(arm_obj)
                else:
                    bpy.context.view_layer.update()
                fname = f"actor_player_{clip_name}_{args.facing}_{idx + 1:02d}@4x.png"
                scene.render.filepath = str(raw_dir / fname)
                bpy.ops.render.render(write_still=True)
        apply_batch_postpass(raw_dir, args.out_dir)


if __name__ == "__main__":
    main()
