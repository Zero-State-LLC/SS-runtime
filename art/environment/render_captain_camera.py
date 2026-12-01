#!/usr/bin/env python3
"""Render D-133 env_camera_captain_idle & env_camera_captain_active (256x384 @4x) from approved camera_master.blend."""
from __future__ import annotations

import subprocess
from pathlib import Path
import bpy

REPO_ROOT = Path(__file__).resolve().parents[2]
CAM_BLEND = REPO_ROOT / "art" / "camera" / "camera_master.blend"
POSTPASS = Path(__file__).resolve().parent / "postpass_env.py"
OUT_DIR = REPO_ROOT / "art" / "environment" / "candidates"


def add_captain_crest(active: bool) -> None:
    # Add an armored brass-rimmed Captain Emitter crown ring & beacon lens around the dome
    bpy.ops.mesh.primitive_torus_add(
        major_radius=0.31, minor_radius=0.042, major_segments=28, minor_segments=12,
        location=(0.0, 0.0, 2.24),
    )
    ring = bpy.context.active_object
    ring.name = "CaptainCrestRing"
    mat_brass = bpy.data.materials.new("CaptainBrassMat")
    mat_brass.use_nodes = True
    nt = mat_brass.node_tree
    nodes, links = nt.nodes, nt.links
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.78
    bsdf.inputs["Metallic"].default_value = 0.28
    geom = nodes.new("ShaderNodeNewGeometry")
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 14.0
    noise.inputs["Detail"].default_value = 6.0
    noise.inputs["Roughness"].default_value = 0.65
    links.new(geom.outputs["Position"], noise.inputs["Vector"])
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.25
    ramp.color_ramp.elements[0].color = (0.14, 0.11, 0.06, 1.0)
    ramp.color_ramp.elements[1].position = 0.78
    ramp.color_ramp.elements[1].color = (0.32, 0.24, 0.12, 1.0)
    links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    ao = nodes.new("ShaderNodeAmbientOcclusion")
    ao.samples = 16
    ao.inputs["Distance"].default_value = 0.25
    mix = nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 0.75
    links.new(ramp.outputs["Color"], mix.inputs["A"])
    links.new(ao.outputs["Color"], mix.inputs["B"])
    links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    ring.data.materials.append(mat_brass)

    # Central crimson/amber optics core (active glows warmly; idle is dark smoked glass)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.14, location=(0.0, -0.17, 2.28))
    eye = bpy.context.active_object
    eye.name = "CaptainOpticEye"
    mat_eye = bpy.data.materials.new("CaptainOpticMat")
    mat_eye.use_nodes = True
    if hasattr(mat_eye, "cycles") and hasattr(mat_eye.cycles, "emission_sampling"):
        mat_eye.cycles.emission_sampling = "NONE"
    ebsdf = mat_eye.node_tree.nodes["Principled BSDF"]
    if active:
        ebsdf.inputs["Base Color"].default_value = (0.95, 0.28, 0.18, 1.0)
        ebsdf.inputs["Emission Color"].default_value = (1.0, 0.32, 0.16, 1.0)
        ebsdf.inputs["Emission Strength"].default_value = 4.5
        ebsdf.inputs["Roughness"].default_value = 0.25
    else:
        ebsdf.inputs["Base Color"].default_value = (0.14, 0.16, 0.20, 1.0)
        ebsdf.inputs["Roughness"].default_value = 0.35
    eye.data.materials.append(mat_eye)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for name, active in (("env_camera_captain_idle", False), ("env_camera_captain_active", True)):
        bpy.ops.wm.open_mainfile(filepath=str(CAM_BLEND))
        add_captain_crest(active)
        scene = bpy.context.scene
        scene.cycles.device = "CPU"
        scene.cycles.use_adaptive_sampling = False
        scene.cycles.use_denoising = False
        scene.cycles.use_light_tree = False
        scene.cycles.seed = 42
        scene.cycles.use_animated_seed = False
        scene.render.threads_mode = "FIXED"
        scene.render.threads = 1
        scene.render.resolution_x = 256
        scene.render.resolution_y = 384
        raw = OUT_DIR / f"_raw_{name}.png"
        scene.render.filepath = str(raw)
        bpy.ops.render.render(write_still=True)
        mode = "captain_active" if active else "captain_idle"
        subprocess.run(["python3", str(POSTPASS), str(raw), str(OUT_DIR / f"{name}@4x.png"), "--mode", mode], check=True)
        raw.unlink()
        print(f"Rendered {name}@4x.png")


if __name__ == "__main__":
    main()
