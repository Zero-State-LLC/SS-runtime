#!/usr/bin/env python3
"""Render all 6 Meshy 7 hero props + 3 upright Blender props (trolley_pole, bike_rack, seismic_brace) for D-133."""
from __future__ import annotations

import math
import subprocess
from pathlib import Path
import bpy
from bpy_extras.object_utils import world_to_camera_view
import mathutils

ENV_DIR = Path(__file__).resolve().parent
SRC_DIR = ENV_DIR / "sources"
OUT_DIR = ENV_DIR / "candidates"
POSTPASS = ENV_DIR / "postpass_env.py"

# Exact asset-catalog-001.json delivery dimensions for the 6 Meshy hero props (3/4 isometric diagonal)
MESHY_PROPS = [
    ("env_prop_street_tree", 384, 512, -38.0, 34.0),
    ("env_prop_hydrant_meters", 256, 256, -28.0, 32.0),
    ("env_prop_newsbox", 192, 256, -34.0, 32.0),
    ("env_prop_bus_shelter", 640, 384, -36.0, 32.0),
    ("env_prop_parklet", 768, 384, -36.0, 34.0),
    ("env_prop_signal_mast", 192, 576, -30.0, 28.0),
]


def reset_scene(w: int, h: int) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 32
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = False
    scene.cycles.seed = 42
    scene.cycles.use_animated_seed = False
    scene.cycles.max_bounces = 4
    scene.cycles.diffuse_bounces = 2
    scene.cycles.glossy_bounces = 1
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 4
    scene.render.film_transparent = True
    scene.render.resolution_x = w
    scene.render.resolution_y = h
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.render.image_settings.compression = 100
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    scene.view_settings.gamma = 1.0

    world = bpy.data.worlds.new("PropWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.56, 0.58, 0.60, 1.0)
    bg.inputs["Strength"].default_value = 0.85

    sun = bpy.data.lights.new("PropKeySun", type="SUN")
    sun.energy = 2.6
    sun.angle = math.radians(18.0)
    sun.color = (1.0, 0.97, 0.92)
    sun_obj = bpy.data.objects.new("PropKeySun", sun)
    bpy.context.collection.objects.link(sun_obj)
    sun_obj.rotation_euler = (math.radians(42.0), math.radians(-15.0), math.radians(-32.0))

    rim = bpy.data.lights.new("PropRimSun", type="SUN")
    rim.energy = 0.65
    rim.angle = math.radians(24.0)
    rim.color = (0.78, 0.86, 0.94)
    rim_obj = bpy.data.objects.new("PropRimSun", rim)
    bpy.context.collection.objects.link(rim_obj)
    rim_obj.rotation_euler = (math.radians(55.0), math.radians(20.0), math.radians(145.0))


def apply_painterly_d124(obj: bpy.types.Object) -> None:
    for mat in obj.data.materials:
        if not mat or not mat.use_nodes:
            continue
        nt = mat.node_tree
        nodes, links = nt.nodes, nt.links
        bsdf = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is None:
            continue
        for pname, val in (("Roughness", 0.92), ("Metallic", 0.04), ("Specular IOR Level", 0.08), ("Coat Weight", 0.0)):
            if pname in bsdf.inputs:
                for link in list(bsdf.inputs[pname].links):
                    links.remove(link)
                bsdf.inputs[pname].default_value = val
        base = bsdf.inputs["Base Color"]
        if base.links:
            src = base.links[0].from_socket
            links.remove(base.links[0])
            hsv = nodes.new("ShaderNodeHueSaturation")
            hsv.inputs["Saturation"].default_value = 1.05
            hsv.inputs["Value"].default_value = 0.95
            links.new(src, hsv.inputs["Color"])
            ao = nodes.new("ShaderNodeAmbientOcclusion")
            ao.samples = 16
            ao.inputs["Distance"].default_value = 0.30
            ao_ramp = nodes.new("ShaderNodeValToRGB")
            ao_ramp.color_ramp.elements[0].position = 0.14
            ao_ramp.color_ramp.elements[0].color = (0.40, 0.39, 0.38, 1.0)
            ao_ramp.color_ramp.elements[1].position = 0.86
            ao_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
            links.new(ao.outputs["AO"], ao_ramp.inputs["Fac"])
            mix = nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 0.80
            links.new(hsv.outputs["Color"], mix.inputs["A"])
            links.new(ao_ramp.outputs["Color"], mix.inputs["B"])
            links.new(mix.outputs["Result"], base)


def fit_ortho_camera(meshes: list[bpy.types.Object], w: int, h: int, azim_deg: float, elev_deg: float, pad: float = 1.18, *, ground_root: tuple[float, float, float] | None = None) -> None:
    """Frame meshes, optionally registering an authored root without changing scale.

    Root registration uses arena-presentation-001's (0.5, 0.125) anchor.
    A root that cannot fit at the original scale fails instead of silently
    shrinking art or clipping it. Unknown Meshy roots remain unregistered.
    """
    cam_data = bpy.data.cameras.new("PropCam")
    cam_data.type = "ORTHO"
    cam_obj = bpy.data.objects.new("PropCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj

    az = math.radians(azim_deg)
    el = math.radians(elev_deg)
    view_dir = mathutils.Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el))).normalized()
    dist = 10.0
    cam_obj.location = view_dir * dist
    cam_obj.rotation_euler = (-view_dir).to_track_quat("-Z", "Y").to_euler()
    bpy.context.view_layer.update()

    # Project all mesh vertices into camera local space to compute exact tight ortho_scale & center
    inv = cam_obj.matrix_world.inverted()
    xs, ys = [], []
    for obj in meshes:
        mw = obj.matrix_world
        for v in obj.data.vertices:
            p = inv @ (mw @ v.co)
            xs.append(p.x)
            ys.append(p.y)
    min_x, max_x = min(xs), max(xs)
    min_y, max_y = min(ys), max(ys)
    span_x = (max_x - min_x) * pad
    span_y = (max_y - min_y) * pad
    aspect = w / float(h)
    if aspect >= 1.0:
        ortho = max(span_x, span_y * aspect)
    else:
        ortho = max(span_y, span_x / aspect)
    cam_data.ortho_scale = ortho

    # First retain the original fitted scale and centered frame. This alone does
    # not register a ground contact; only an explicit authored root can do that.
    cx = 0.5 * (min_x + max_x)
    cy = 0.5 * (min_y + max_y)
    right = cam_obj.matrix_world.to_3x3() @ mathutils.Vector((1, 0, 0))
    up = cam_obj.matrix_world.to_3x3() @ mathutils.Vector((0, 1, 0))
    cam_obj.location += right * cx + up * cy
    bpy.context.view_layer.update()

    if ground_root is not None:
        root = mathutils.Vector(ground_root)
        local_root = cam_obj.matrix_world.inverted() @ root
        view_height = ortho / max(1.0, aspect)
        # Target X=0.5 is the center. Target Y=0.125 is 0.375 below it.
        cam_obj.location += right * local_root.x + up * (local_root.y + 0.375 * view_height)
        bpy.context.view_layer.update()
        projected = world_to_camera_view(bpy.context.scene, cam_obj, root)
        if abs(projected.x - 0.5) > 1e-5 or abs(projected.y - 0.125) > 1e-5:
            raise ValueError(f"Ground root failed registration: {tuple(projected)}")
        # Four source pixels reserve the existing postpass's two-pixel ink edge.
        for obj in meshes:
            for vertex in obj.data.vertices:
                p = world_to_camera_view(bpy.context.scene, cam_obj, obj.matrix_world @ vertex.co)
                if not (4 / w <= p.x <= 1 - 4 / w and 4 / h <= p.y <= 1 - 4 / h):
                    raise ValueError("Registered ground root clips at unchanged scale; needs explicit source review")


def render_meshy_props() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for name, w, h, az, el in MESHY_PROPS:
        glb = SRC_DIR / f"meshy_{name}.glb"
        assert glb.is_file(), f"Missing {glb}"
        reset_scene(w, h)
        bpy.ops.import_scene.gltf(filepath=str(glb))
        meshes = [o for o in bpy.data.objects if o.type == "MESH"]
        for m in meshes:
            apply_painterly_d124(m)
        fit_ortho_camera(meshes, w, h, az, el, pad=1.18)
        raw = OUT_DIR / f"_raw_{name}.png"
        bpy.context.scene.render.filepath = str(raw)
        bpy.ops.render.render(write_still=True)
        subprocess.run(["python3", str(POSTPASS), str(raw), str(OUT_DIR / f"{name}@4x.png"), "--mode", "prop"], check=True)
        raw.unlink()
        print(f"Rendered Meshy prop {name}@4x.png ({w}x{h})")


def make_simple_mat(name: str, rgba: tuple[float, float, float], rough=0.82, metal=0.22) -> bpy.types.Material:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = rgba + (1.0,)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    return mat


def render_blender_upright_props() -> None:
    # 1. env_prop_trolley_pole (128x640 @4x): SF historic fluted cast-iron overhead trolley wire pole with brass collar
    reset_scene(128, 640)
    m_iron = make_simple_mat("TrolleyIron", (0.24, 0.27, 0.29), rough=0.80, metal=0.28)
    m_brass = make_simple_mat("TrolleyBrass", (0.55, 0.44, 0.25), rough=0.68, metal=0.38)
    objs = []
    for z, r1, r2, h, mat in [
        (0.18, 0.14, 0.11, 0.36, m_brass),
        (0.45, 0.11, 0.085, 0.20, m_iron),
        (2.40, 0.075, 0.055, 3.80, m_iron),
        (4.32, 0.09, 0.09, 0.08, m_brass),
    ]:
        bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=r1, radius2=r2, depth=h, location=(0, 0, z))
        o = bpy.context.active_object
        o.data.materials.append(mat)
        objs.append(o)
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.025, depth=0.55, location=(0, 0, 3.95), rotation=(0, math.radians(90), 0))
    o = bpy.context.active_object
    o.data.materials.append(m_iron)
    objs.append(o)
    fit_ortho_camera(objs, 128, 640, 0.0, 28.0, pad=1.22, ground_root=(0.0, 0.0, 0.0))
    raw = OUT_DIR / "_raw_env_prop_trolley_pole.png"
    bpy.context.scene.render.filepath = str(raw)
    bpy.ops.render.render(write_still=True)
    subprocess.run(["python3", str(POSTPASS), str(raw), str(OUT_DIR / "env_prop_trolley_pole@4x.png"), "--mode", "prop"], check=True)
    raw.unlink()

    # 2. env_prop_bike_rack (384x192 @4x): 3-loop weathered dark steel sidewalk staple bike rack on mounting rail
    reset_scene(384, 192)
    m_steel = make_simple_mat("RackSteel", (0.28, 0.30, 0.33), rough=0.74, metal=0.35)
    objs = []
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.03))
    base = bpy.context.active_object
    base.scale = (1.65, 0.36, 0.06)
    base.data.materials.append(m_steel)
    objs.append(base)
    for x in (-0.55, 0.0, 0.55):
        for y in (-0.12, 0.12):
            bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.032, depth=0.58, location=(x, y, 0.32))
            leg = bpy.context.active_object
            leg.data.materials.append(m_steel)
            objs.append(leg)
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.032, depth=0.28, location=(x, 0, 0.60), rotation=(math.radians(90), 0, 0))
        bar = bpy.context.active_object
        bar.data.materials.append(m_steel)
        objs.append(bar)
    # SS-runtime#280: its center-ground root needs a scale-changing source review.
    # Preserve the existing rack until that decision; do not claim it registered.
    fit_ortho_camera(objs, 384, 192, -35.0, 34.0, pad=1.22)
    raw = OUT_DIR / "_raw_env_prop_bike_rack.png"
    bpy.context.scene.render.filepath = str(raw)
    bpy.ops.render.render(write_still=True)
    subprocess.run(["python3", str(POSTPASS), str(raw), str(OUT_DIR / "env_prop_bike_rack@4x.png"), "--mode", "prop"], check=True)
    raw.unlink()

    # 3. env_prop_seismic_brace (256x512 @4x): SF riveted steel X-frame seismic retrofit brace with brass gusset plate
    reset_scene(256, 512)
    m_beam = make_simple_mat("SeismicBeam", (0.26, 0.28, 0.31), rough=0.80, metal=0.30)
    m_gusset = make_simple_mat("SeismicGusset", (0.56, 0.45, 0.26), rough=0.72, metal=0.35)
    objs = []
    for x in (-0.42, 0.42):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x, 0, 1.35))
        c = bpy.context.active_object
        c.scale = (0.14, 0.14, 2.70)
        c.data.materials.append(m_beam)
        objs.append(c)
    for ang in (22.0, -22.0):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 1.35), rotation=(0, math.radians(ang), 0))
        d = bpy.context.active_object
        d.scale = (0.11, 0.10, 2.55)
        d.data.materials.append(m_beam)
        objs.append(d)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 1.35))
    g = bpy.context.active_object
    g.scale = (0.30, 0.16, 0.36)
    g.data.materials.append(m_gusset)
    objs.append(g)
    fit_ortho_camera(objs, 256, 512, -25.0, 28.0, pad=1.22, ground_root=(0.0, 0.0, 0.0))
    raw = OUT_DIR / "_raw_env_prop_seismic_brace.png"
    bpy.context.scene.render.filepath = str(raw)
    bpy.ops.render.render(write_still=True)
    subprocess.run(["python3", str(POSTPASS), str(raw), str(OUT_DIR / "env_prop_seismic_brace@4x.png"), "--mode", "prop"], check=True)
    raw.unlink()
    print("Rendered 3 upright Blender props.")


if __name__ == "__main__":
    render_meshy_props()
    render_blender_upright_props()
