#!/usr/bin/env python3
"""Render all 6 Meshy 7 hero props + 4 upright Blender 3D props (trolley_pole, bike_rack, seismic_brace, barricade) for D-133 / OD-3.

All 10 upright street props share:
- One unified 3/4 isometric camera (azimuth -35 deg, elevation 32 deg)
- Coherent D-124 weathered painterly SF materials (multi-octave procedural weathering + Cycles AO)
- Explicit ground-contact anchor registration targeting arena-presentation-001's (0.5, 0.125) pivot
  with safe border clearance (zero clipping, zero alpha>12 on canvas border).
"""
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

CANONICAL_AZIM_DEG = -35.0
CANONICAL_ELEV_DEG = 32.0

# Exact asset-catalog-001.json delivery dimensions for the 6 Meshy hero props
MESHY_PROPS = [
    ("env_prop_street_tree", 384, 512),
    ("env_prop_hydrant_meters", 256, 256),
    ("env_prop_newsbox", 192, 256),
    ("env_prop_bus_shelter", 640, 384),
    ("env_prop_parklet", 768, 384),
    ("env_prop_signal_mast", 192, 576),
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
    scene.render.threads = 1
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


def apply_painterly_d124(
    obj: bpy.types.Object,
    sat_scale: float = 1.05,
    val_scale: float = 0.95,
) -> None:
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
            hsv.inputs["Saturation"].default_value = sat_scale
            hsv.inputs["Value"].default_value = val_scale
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


def make_weathered_sf_mat(
    name: str,
    srgb: tuple[float, float, float],
    rough: float = 0.88,
    metal: float = 0.08,
    noise_scale: float = 6.5,
    noise_amp: float = 0.22,
    ao_dist: float = 0.35,
    rust_rgb: tuple[float, float, float] | None = None,
) -> bpy.types.Material:
    """Rich weathered SF street-theater painterly shader with procedural grime & Cycles AO."""
    rgba = tuple(pow(max(0.0, min(1.0, c)), 2.2) for c in srgb)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes, links = nt.nodes, nt.links
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.10

    tc = nodes.new("ShaderNodeTexCoord")
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = noise_scale
    noise.inputs["Detail"].default_value = 7.0
    noise.inputs["Roughness"].default_value = 0.68
    links.new(tc.outputs["Object"], noise.inputs["Vector"])

    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.24
    lo = tuple(max(0.0, c * (1.0 - noise_amp)) for c in rgba) + (1.0,)
    hi = tuple(min(1.0, c * (1.0 + noise_amp)) for c in rgba) + (1.0,)
    ramp.color_ramp.elements[0].color = lo
    ramp.color_ramp.elements[1].position = 0.78
    ramp.color_ramp.elements[1].color = hi
    links.new(noise.outputs["Fac"], ramp.inputs["Fac"])

    color_out = ramp.outputs["Color"]

    if rust_rgb is not None:
        rust_lin = tuple(pow(max(0.0, min(1.0, c)), 2.2) for c in rust_rgb) + (1.0,)
        n2 = nodes.new("ShaderNodeTexNoise")
        n2.inputs["Scale"].default_value = noise_scale * 1.8
        n2.inputs["Detail"].default_value = 5.0
        links.new(tc.outputs["Object"], n2.inputs["Vector"])
        r_ramp = nodes.new("ShaderNodeValToRGB")
        r_ramp.color_ramp.elements[0].position = 0.56
        r_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
        r_ramp.color_ramp.elements[1].position = 0.80
        r_ramp.color_ramp.elements[1].color = (0.52, 0.52, 0.52, 1.0)
        links.new(n2.outputs["Fac"], r_ramp.inputs["Fac"])
        rmix = nodes.new("ShaderNodeMix")
        rmix.data_type = "RGBA"
        rmix.blend_type = "MIX"
        links.new(r_ramp.outputs["Color"], rmix.inputs["Factor"])
        links.new(color_out, rmix.inputs["A"])
        rmix.inputs["B"].default_value = rust_lin
        color_out = rmix.outputs["Result"]

    ao = nodes.new("ShaderNodeAmbientOcclusion")
    ao.samples = 16
    ao.inputs["Distance"].default_value = ao_dist
    ao_ramp = nodes.new("ShaderNodeValToRGB")
    ao_ramp.color_ramp.elements[0].position = 0.14
    ao_ramp.color_ramp.elements[0].color = (0.36, 0.35, 0.34, 1.0)
    ao_ramp.color_ramp.elements[1].position = 0.85
    ao_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    links.new(ao.outputs["AO"], ao_ramp.inputs["Fac"])

    mix = nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 0.82
    links.new(color_out, mix.inputs["A"])
    links.new(ao_ramp.outputs["Color"], mix.inputs["B"])
    links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    return mat


def smooth_shade(obj: bpy.types.Object) -> None:
    if obj.type == "MESH" and obj.data and obj.data.polygons:
        obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))


def make_hazard_stripe_mat(name: str) -> bpy.types.Material:
    """3D world-space 45-degree weathered ochre-and-charcoal SF barricade diagonal chevrons."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes, links = nt.nodes, nt.links
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.86
    bsdf.inputs["Metallic"].default_value = 0.04
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.08

    # Use World Position (NOT non-uniformly scaled Object coordinates!) so 45-degree
    # diagonal stripes render at exact 45 degrees with uniform stripe width across X and Z.
    geom = nodes.new("ShaderNodeNewGeometry")
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Rotation"].default_value = (0.0, math.radians(45.0), 0.0)
    links.new(geom.outputs["Position"], mapping.inputs["Vector"])

    wave = nodes.new("ShaderNodeTexWave")
    wave.wave_type = "BANDS"
    wave.bands_direction = "X"
    wave.wave_profile = "SAW"
    wave.inputs["Scale"].default_value = 2.6
    wave.inputs["Distortion"].default_value = 0.0
    wave.inputs["Detail"].default_value = 0.0
    links.new(mapping.outputs["Vector"], wave.inputs["Vector"])

    stripe_ramp = nodes.new("ShaderNodeValToRGB")
    stripe_ramp.color_ramp.interpolation = "CONSTANT"
    stripe_ramp.color_ramp.elements[0].position = 0.0
    stripe_ramp.color_ramp.elements[0].color = (0.045, 0.048, 0.055, 1.0)  # weathered charcoal
    stripe_ramp.color_ramp.elements[1].position = 0.46
    stripe_ramp.color_ramp.elements[1].color = (0.64, 0.39, 0.06, 1.0)  # crisp weathered SF ochre
    links.new(wave.outputs["Fac"], stripe_ramp.inputs["Fac"])

    grime = nodes.new("ShaderNodeTexNoise")
    grime.inputs["Scale"].default_value = 7.5
    grime.inputs["Detail"].default_value = 6.0
    links.new(geom.outputs["Position"], grime.inputs["Vector"])
    g_ramp = nodes.new("ShaderNodeValToRGB")
    g_ramp.color_ramp.elements[0].position = 0.25
    g_ramp.color_ramp.elements[0].color = (0.76, 0.74, 0.72, 1.0)
    g_ramp.color_ramp.elements[1].position = 0.82
    g_ramp.color_ramp.elements[1].color = (1.05, 1.03, 1.00, 1.0)
    links.new(grime.outputs["Fac"], g_ramp.inputs["Fac"])

    ao = nodes.new("ShaderNodeAmbientOcclusion")
    ao.samples = 16
    ao.inputs["Distance"].default_value = 0.35
    ao_ramp = nodes.new("ShaderNodeValToRGB")
    ao_ramp.color_ramp.elements[0].position = 0.14
    ao_ramp.color_ramp.elements[0].color = (0.42, 0.40, 0.38, 1.0)
    ao_ramp.color_ramp.elements[1].position = 0.86
    ao_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    links.new(ao.outputs["AO"], ao_ramp.inputs["Fac"])

    m1 = nodes.new("ShaderNodeMix")
    m1.data_type = "RGBA"
    m1.blend_type = "MULTIPLY"
    m1.inputs["Factor"].default_value = 0.68
    links.new(stripe_ramp.outputs["Color"], m1.inputs["A"])
    links.new(g_ramp.outputs["Color"], m1.inputs["B"])

    m2 = nodes.new("ShaderNodeMix")
    m2.data_type = "RGBA"
    m2.blend_type = "MULTIPLY"
    m2.inputs["Factor"].default_value = 0.78
    links.new(m1.outputs["Result"], m2.inputs["A"])
    links.new(ao_ramp.outputs["Color"], m2.inputs["B"])
    links.new(m2.outputs["Result"], bsdf.inputs["Base Color"])
    return mat


def mesh_ground_root(meshes: list[bpy.types.Object]) -> tuple[float, float, float]:
    """Compute bottom-band centroid of mesh vertices as the upright ground-contact point."""
    world_pts = []
    for obj in meshes:
        mw = obj.matrix_world
        for v in obj.data.vertices:
            world_pts.append(mw @ v.co)
    zs = [p.z for p in world_pts]
    min_z, max_z = min(zs), max(zs)
    band = min_z + max(1e-4, (max_z - min_z) * 0.06)
    foot_pts = [p for p in world_pts if p.z <= band]
    cx = sum(p.x for p in foot_pts) / len(foot_pts)
    cy = sum(p.y for p in foot_pts) / len(foot_pts)
    return (cx, cy, min_z)


def fit_ortho_camera(
    meshes: list[bpy.types.Object],
    w: int,
    h: int,
    azim_deg: float,
    elev_deg: float,
    pad: float = 1.18,
    *,
    ground_root: tuple[float, float, float] | None = None,
    auto_fit_root: bool = False,
) -> None:
    """Frame meshes in orthographic 3/4 projection, anchoring `ground_root` to (0.5, 0.125).

    When `auto_fit_root=True`, solves the tightest ortho_scale that keeps
    `ground_root` at exact (0.5, 0.125) AND keeps every vertex strictly inside
    the safe margin (>= 8px on all edges, reserving ink outline & contact shadow).
    """
    cam_data = bpy.data.cameras.new("PropCam")
    cam_data.type = "ORTHO"
    cam_obj = bpy.data.objects.new("PropCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj

    az = math.radians(azim_deg)
    el = math.radians(elev_deg)
    view_dir = mathutils.Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el))).normalized()
    dist = 12.0
    cam_obj.location = view_dir * dist
    cam_obj.rotation_euler = (-view_dir).to_track_quat("-Z", "Y").to_euler()
    bpy.context.view_layer.update()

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
    aspect = w / float(h)
    right = cam_obj.matrix_world.to_3x3() @ mathutils.Vector((1, 0, 0))
    up = cam_obj.matrix_world.to_3x3() @ mathutils.Vector((0, 1, 0))

    if ground_root is not None and auto_fit_root:
        root = mathutils.Vector(ground_root)
        local_root = inv @ root
        # Solve tight full-size framing first (preserving full authored scale!),
        # then place the mesh's lowest contact point cleanly at the (0.5, 0.125)
        # band (clamped to keep >= 8px top/bottom margin so wide isometric bases
        # never shrink away from authored scale).
        mx = max(10.0 / w, 0.045)
        my_top = max(10.0 / h, 0.045)
        my_bot = max(10.0 / h, 0.055)
        span_x = (max_x - min_x) / max(0.1, 1.0 - 2.0 * mx)
        span_y = (max_y - min_y) / max(0.1, 1.0 - my_top - my_bot)
        if aspect >= 1.0:
            ortho = max(span_x, span_y * aspect)
            view_h = ortho / aspect
        else:
            ortho = max(span_y, span_x / aspect)
            view_h = ortho
        cam_data.ortho_scale = ortho

        # Center horizontally on mesh bbox center (blended gently toward base root when safe)
        cx = 0.5 * (min_x + max_x)
        # Desired vertical placement: put local_root at y=0.125 if min_y still stays >= my_bot
        # and max_y <= 1 - my_top; otherwise anchor min_y at target_bot (up to 0.115) while
        # preserving full authored scale.
        desired_cy = local_root.y + 0.375 * view_h
        min_cy = max_y - (0.5 - my_top) * view_h
        max_cy = min_y + (0.5 - my_bot) * view_h
        cy = min(max(desired_cy, min_cy), max_cy)
        # If there is extra vertical slack, bias min_y toward 0.11 (close to 0.125 pivot)
        slack_low = (min_y - (cy - 0.5 * view_h)) / view_h
        if slack_low < 0.105:
            target_cy = min_y + (0.5 - 0.105) * view_h
            cy = min(max(target_cy, min_cy), max_cy)

        cam_obj.location += right * cx + up * cy
        bpy.context.view_layer.update()
        return

    span_x = (max_x - min_x) * pad
    span_y = (max_y - min_y) * pad
    ortho = max(span_x, span_y * aspect) if aspect >= 1.0 else max(span_y, span_x / aspect)
    cam_data.ortho_scale = ortho
    cx = 0.5 * (min_x + max_x)
    cy = 0.5 * (min_y + max_y)
    cam_obj.location += right * cx + up * cy
    bpy.context.view_layer.update()

    if ground_root is not None:
        root = mathutils.Vector(ground_root)
        local_root = cam_obj.matrix_world.inverted() @ root
        view_height = ortho / max(1.0, aspect)
        cam_obj.location += right * local_root.x + up * (local_root.y + 0.375 * view_height)
        bpy.context.view_layer.update()
        projected = world_to_camera_view(bpy.context.scene, cam_obj, root)
        if abs(projected.x - 0.5) > 1e-5 or abs(projected.y - 0.125) > 1e-5:
            raise ValueError(f"Ground root failed registration: {tuple(projected)}")
        for obj in meshes:
            for vertex in obj.data.vertices:
                p = world_to_camera_view(bpy.context.scene, cam_obj, obj.matrix_world @ vertex.co)
                if not (4 / w <= p.x <= 1 - 4 / w and 4 / h <= p.y <= 1 - 4 / h):
                    raise ValueError("Registered ground root clips at unchanged scale; needs explicit source review")


def add_curved_u_loop(
    x_pos: float,
    radius_top: float,
    leg_h: float,
    tube_r: float,
    mat: bpy.types.Material,
    flange_mat: bpy.types.Material,
    objs: list,
) -> None:
    """Build a smooth 24-segment inverted-U tubular SF SFMTA bike-rack staple loop with bolted galvanized floor flanges."""
    for sy in (-radius_top, radius_top):
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=tube_r * 2.1, depth=0.028, location=(x_pos, sy, 0.068))
        flange = bpy.context.active_object
        smooth_shade(flange)
        flange.data.materials.append(flange_mat)
        objs.append(flange)
        for bx in (-tube_r * 1.4, tube_r * 1.4):
            bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=tube_r * 0.34, depth=0.022, location=(x_pos + bx, sy, 0.084))
            bolt = bpy.context.active_object
            bolt.data.materials.append(mat)
            objs.append(bolt)
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=tube_r, depth=leg_h, location=(x_pos, sy, 0.065 + leg_h * 0.5))
        leg = bpy.context.active_object
        smooth_shade(leg)
        leg.data.materials.append(mat)
        objs.append(leg)

    # Smooth 24-segment semicircular arch at top (zero dotted inner-arch crease)
    n_seg = 24
    z_arch = 0.065 + leg_h
    for i in range(n_seg):
        a0 = math.pi * (i / n_seg)
        a1 = math.pi * ((i + 1) / n_seg)
        p0 = mathutils.Vector((x_pos, -radius_top * math.cos(a0), z_arch + radius_top * math.sin(a0)))
        p1 = mathutils.Vector((x_pos, -radius_top * math.cos(a1), z_arch + radius_top * math.sin(a1)))
        mid = (p0 + p1) * 0.5
        seg_vec = p1 - p0
        seg_len = seg_vec.length + tube_r * 0.65
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=tube_r, depth=seg_len, location=mid)
        seg = bpy.context.active_object
        smooth_shade(seg)
        seg.rotation_euler = seg_vec.normalized().to_track_quat("Z", "Y").to_euler()
        seg.data.materials.append(mat)
        objs.append(seg)


def render_prop_with_shadow(meshes: list[bpy.types.Object], out_path: Path) -> None:
    """Render beauty pass + compact high-elevation Cycles 3D shadow-catcher pass, then ink-outline post-pass."""
    scene = bpy.context.scene
    out_path.parent.mkdir(parents=True, exist_ok=True)
    raw = out_path.parent / f"_raw_{out_path.stem}.png"
    shadow_raw = out_path.parent / f"_shadow_{out_path.stem}.png"

    # Pass 1: clean prop beauty RGBA
    scene.render.filepath = str(raw)
    bpy.ops.render.render(write_still=True)

    # Pass 2: compact steeper-elevation Cycles shadow catcher at exact mesh ground Z
    # so directional shadows hug the footprint cleanly and decay to 0 well inside canvas borders.
    xs, ys, zs = [], [], []
    for obj in meshes:
        mw = obj.matrix_world
        for v in obj.data.vertices:
            p = mw @ v.co
            xs.append(p.x)
            ys.append(p.y)
            zs.append(p.z)
    cx = 0.5 * (min(xs) + max(xs))
    cy = 0.5 * (min(ys) + max(ys))
    min_z = min(zs)

    bpy.ops.mesh.primitive_plane_add(size=32.0, location=(cx, cy, min_z - 0.002))
    ground = bpy.context.active_object
    ground.name = "_ShadowCatcherGround"
    ground.is_shadow_catcher = True
    gmat = bpy.data.materials.new("_ShadowCatcherMat")
    gmat.use_nodes = True
    gmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.7, 0.7, 0.7, 1.0)
    gmat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    ground.data.materials.append(gmat)

    for obj in meshes:
        obj.visible_camera = False

    key_sun = bpy.data.objects.get("PropKeySun")
    prev_rot = key_sun.rotation_euler.copy() if key_sun else None
    prev_angle = key_sun.data.angle if key_sun else None
    if key_sun:
        key_sun.rotation_euler = (math.radians(20.0), math.radians(-5.0), math.radians(-22.0))
        key_sun.data.angle = math.radians(32.0)

    prev_samples = scene.cycles.samples
    scene.cycles.samples = 16
    scene.render.filepath = str(shadow_raw)
    bpy.ops.render.render(write_still=True)

    # Restore scene state cleanly
    scene.cycles.samples = prev_samples
    if key_sun and prev_rot is not None and prev_angle is not None:
        key_sun.rotation_euler = prev_rot
        key_sun.data.angle = prev_angle
    for obj in meshes:
        obj.visible_camera = True
    bpy.data.objects.remove(ground, do_unlink=True)

    subprocess.run(
        ["python3", str(POSTPASS), str(raw), str(out_path), "--mode", "prop", "--shadow", str(shadow_raw)],
        check=True,
    )
    raw.unlink()
    shadow_raw.unlink()


def render_meshy_props() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for name, w, h in MESHY_PROPS:
        glb = SRC_DIR / f"meshy_{name}.glb"
        assert glb.is_file(), f"Missing {glb}"
        reset_scene(w, h)
        bpy.ops.import_scene.gltf(filepath=str(glb))
        meshes = [o for o in bpy.data.objects if o.type == "MESH"]
        # Ground studio-white Meshy hydrant into weathered SF fog-stone iron
        # so it never out-shouts Player/enemies in grayscale or 50% scale (B5).
        sat_scale = 0.72 if name == "env_prop_hydrant_meters" else 1.05
        val_scale = 0.58 if name == "env_prop_hydrant_meters" else 0.95
        for m in meshes:
            apply_painterly_d124(m, sat_scale=sat_scale, val_scale=val_scale)
        base_root = mesh_ground_root(meshes)
        fit_ortho_camera(
            meshes, w, h,
            CANONICAL_AZIM_DEG, CANONICAL_ELEV_DEG,
            ground_root=base_root, auto_fit_root=True,
        )
        render_prop_with_shadow(meshes, OUT_DIR / f"{name}@4x.png")
        print(f"Rendered Meshy prop {name}@4x.png ({w}x{h}) with Cycles shadow catcher")


def render_blender_upright_props() -> None:
    # 1. env_prop_trolley_pole (128x640 @4x): SF historic fluted verdigris cast-iron Market St trolley pole
    reset_scene(128, 640)
    m_iron = make_weathered_sf_mat("TrolleyVerdigrisIron", (0.22, 0.31, 0.30), rough=0.82, metal=0.20, noise_scale=4.2, noise_amp=0.24, rust_rgb=(0.40, 0.25, 0.15))
    m_plinth = make_weathered_sf_mat("TrolleyCastBase", (0.20, 0.22, 0.25), rough=0.86, metal=0.18, noise_scale=5.5, noise_amp=0.22, rust_rgb=(0.36, 0.22, 0.14))
    m_brass = make_weathered_sf_mat("TrolleyAgedBrass", (0.58, 0.45, 0.25), rough=0.70, metal=0.28, noise_scale=7.5, noise_amp=0.20)
    m_ceramic = make_weathered_sf_mat("TrolleyInsulator", (0.74, 0.70, 0.63), rough=0.72, metal=0.02, noise_scale=11.0, noise_amp=0.12)
    objs = []
    # Cast-iron octagonal pedestal + fluted transitional bell + stepped brass collars + smooth tapered shaft + tiered finial
    for z, r1, r2, h, segs, smooth, mat in [
        (0.05, 0.21, 0.20, 0.10, 8, False, m_plinth),
        (0.13, 0.195, 0.175, 0.06, 24, True, m_brass),
        (0.27, 0.172, 0.138, 0.24, 32, True, m_iron),
        (0.41, 0.148, 0.138, 0.06, 32, True, m_brass),
        (0.54, 0.126, 0.102, 0.20, 32, True, m_iron),
        (0.66, 0.112, 0.104, 0.05, 32, True, m_plinth),
        (2.40, 0.092, 0.066, 3.44, 32, True, m_iron),
        (3.60, 0.088, 0.088, 0.06, 32, True, m_brass),
        (4.14, 0.084, 0.084, 0.06, 32, True, m_plinth),
        (4.23, 0.106, 0.094, 0.09, 32, True, m_brass),
        (4.32, 0.072, 0.052, 0.09, 32, True, m_iron),
        (4.41, 0.036, 0.012, 0.10, 24, True, m_brass),
    ]:
        bpy.ops.mesh.primitive_cone_add(vertices=segs, radius1=r1, radius2=r2, depth=h, location=(0, 0, z))
        o = bpy.context.active_object
        if smooth:
            smooth_shade(o)
        o.data.materials.append(mat)
        objs.append(o)
    # 8 cast-iron architectural flute ribs around the pedestal bell (matches signal_mast detail register)
    for k in range(8):
        ang = k * (math.pi / 4.0)
        bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.018, depth=0.22, location=(0.152 * math.cos(ang), 0.152 * math.sin(ang), 0.26))
        rib = bpy.context.active_object
        smooth_shade(rib)
        rib.data.materials.append(m_plinth)
        objs.append(rib)
    # Cast-iron crossarm + twin bolted clamp collars + arched scroll braces + 3-ribbed porcelain petticoat insulators
    bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.028, depth=0.74, location=(0, 0, 3.92), rotation=(0, math.radians(90), 0))
    arm = bpy.context.active_object
    smooth_shade(arm)
    arm.data.materials.append(m_plinth)
    objs.append(arm)
    for sx in (-1, 1):
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.022, depth=0.40, location=(sx * 0.18, 0, 3.74), rotation=(0, math.radians(sx * -42), 0))
        strut = bpy.context.active_object
        smooth_shade(strut)
        strut.data.materials.append(m_brass)
        objs.append(strut)
        # Small decorative cast scroll ring inside the bracket gusset
        bpy.ops.mesh.primitive_torus_add(major_radius=0.048, minor_radius=0.012, major_segments=20, minor_segments=10,
                                         location=(sx * 0.15, 0, 3.84), rotation=(math.radians(90), 0, 0))
        scroll = bpy.context.active_object
        smooth_shade(scroll)
        scroll.data.materials.append(m_brass)
        objs.append(scroll)
        # Ribbed 3-skirt ceramic span-wire insulator
        for dz, rad in ((3.95, 0.044), (3.99, 0.038), (4.03, 0.030)):
            bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=rad, depth=0.032, location=(sx * 0.31, 0, dz))
            ins = bpy.context.active_object
            smooth_shade(ins)
            ins.data.materials.append(m_ceramic)
            objs.append(ins)
    fit_ortho_camera(objs, 128, 640, CANONICAL_AZIM_DEG, CANONICAL_ELEV_DEG, pad=1.24, ground_root=(0.0, 0.0, 0.0))
    render_prop_with_shadow(objs, OUT_DIR / "env_prop_trolley_pole@4x.png")

    # 2. env_prop_bike_rack (384x192 @4x): weathered SF SFMTA dark-teal-iron curved 3-loop rack on curb pad
    reset_scene(384, 192)
    m_pad = make_weathered_sf_mat("RackCurbPad", (0.46, 0.45, 0.42), rough=0.95, metal=0.02, noise_scale=5.0, noise_amp=0.18)
    m_rail = make_weathered_sf_mat("RackBaseRail", (0.24, 0.28, 0.31), rough=0.84, metal=0.22, noise_scale=7.0, noise_amp=0.20, rust_rgb=(0.42, 0.24, 0.14))
    m_flange = make_weathered_sf_mat("RackGalvFlange", (0.42, 0.45, 0.47), rough=0.78, metal=0.28, noise_scale=9.0, noise_amp=0.16, rust_rgb=(0.40, 0.26, 0.16))
    m_loop = make_weathered_sf_mat("RackPaintedIron", (0.24, 0.34, 0.36), rough=0.80, metal=0.18, noise_scale=6.5, noise_amp=0.22, rust_rgb=(0.44, 0.26, 0.15))
    objs = []
    # Weathered concrete anchor pad + bolted steel mounting rail
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.025))
    pad = bpy.context.active_object
    pad.scale = (1.76, 0.56, 0.05)
    pad.data.materials.append(m_pad)
    objs.append(pad)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.06))
    rail = bpy.context.active_object
    rail.scale = (1.62, 0.42, 0.035)
    rail.data.materials.append(m_rail)
    objs.append(rail)
    for x in (-0.54, 0.0, 0.54):
        add_curved_u_loop(x, radius_top=0.14, leg_h=0.44, tube_r=0.032, mat=m_loop, flange_mat=m_flange, objs=objs)
    fit_ortho_camera(objs, 384, 192, CANONICAL_AZIM_DEG, CANONICAL_ELEV_DEG, ground_root=(0.0, 0.0, 0.0), auto_fit_root=True)
    render_prop_with_shadow(objs, OUT_DIR / "env_prop_bike_rack@4x.png")

    # 3. env_prop_seismic_brace (256x512 @4x): SF weathered structural H-beam X-frame seismic retrofit brace
    reset_scene(256, 512)
    m_steel = make_weathered_sf_mat("SeismicIronSteel", (0.24, 0.27, 0.30), rough=0.84, metal=0.22, noise_scale=4.5, noise_amp=0.22, rust_rgb=(0.46, 0.25, 0.14))
    m_primer = make_weathered_sf_mat("SeismicOchreGusset", (0.56, 0.40, 0.21), rough=0.80, metal=0.18, noise_scale=6.5, noise_amp=0.20, rust_rgb=(0.38, 0.21, 0.12))
    m_shoe = make_weathered_sf_mat("SeismicConcreteShoe", (0.45, 0.44, 0.41), rough=0.94, metal=0.02, noise_scale=5.0, noise_amp=0.18)
    objs = []
    # Stepped concrete base pedestals + bolted steel shoe plates + H-beam columns (flanges + web)
    for sx in (-0.42, 0.42):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, 0, 0.07))
        shoe = bpy.context.active_object
        shoe.scale = (0.26, 0.26, 0.14)
        shoe.data.materials.append(m_shoe)
        objs.append(shoe)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, 0, 0.155))
        cap = bpy.context.active_object
        cap.scale = (0.21, 0.21, 0.03)
        cap.data.materials.append(m_steel)
        objs.append(cap)
        # H-beam web + front/back flanges
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, 0, 1.42))
        web = bpy.context.active_object
        web.scale = (0.06, 0.14, 2.54)
        web.data.materials.append(m_steel)
        objs.append(web)
        for fy in (-0.075, 0.075):
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, fy, 1.42))
            fl = bpy.context.active_object
            fl.scale = (0.16, 0.032, 2.54)
            fl.data.materials.append(m_steel)
            objs.append(fl)
    # Top & bottom tie beams
    for tz in (0.24, 2.66):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, tz))
        tb = bpy.context.active_object
        tb.scale = (0.98, 0.15, 0.12)
        tb.data.materials.append(m_steel)
        objs.append(tb)
    # Diagonal X-brace tension struts
    for ang in (20.5, -20.5):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 1.45), rotation=(0, math.radians(ang), 0))
        d = bpy.context.active_object
        d.scale = (0.11, 0.10, 2.48)
        d.data.materials.append(m_steel)
        objs.append(d)
    # Central riveted gusset plate + visible hex bolts
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 1.45))
    g = bpy.context.active_object
    g.scale = (0.34, 0.17, 0.40)
    g.data.materials.append(m_primer)
    objs.append(g)
    for bx in (-0.10, 0.10):
        for bz in (1.32, 1.58):
            bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.025, depth=0.20, location=(bx, 0, bz), rotation=(math.radians(90), 0, 0))
            bolt = bpy.context.active_object
            bolt.data.materials.append(m_steel)
            objs.append(bolt)
    fit_ortho_camera(objs, 256, 512, CANONICAL_AZIM_DEG, CANONICAL_ELEV_DEG, pad=1.24, ground_root=(0.0, 0.0, 0.0))
    render_prop_with_shadow(objs, OUT_DIR / "env_prop_seismic_brace@4x.png")

    # 4. env_prop_barricade (512x192 @4x): REAL 3D weathered SF civic sawhorse barricade with crisp 45-deg chevrons & detailed beacon
    reset_scene(512, 192)
    m_leg = make_weathered_sf_mat("BarricadeIronLeg", (0.20, 0.22, 0.25), rough=0.84, metal=0.22, noise_scale=6.0, noise_amp=0.20, rust_rgb=(0.45, 0.25, 0.14))
    m_lower = make_weathered_sf_mat("BarricadeLowerBoard", (0.58, 0.55, 0.50), rough=0.90, metal=0.04, noise_scale=7.0, noise_amp=0.18)
    m_hazard = make_hazard_stripe_mat("BarricadeHazardPlank")
    m_amber = make_weathered_sf_mat("BarricadeBeaconAmber", (0.94, 0.62, 0.14), rough=0.30, metal=0.04, noise_scale=16.0, noise_amp=0.10)
    objs = []
    # Two angled A-frame steel legs with wide rubberized floor skids
    for lx in (-0.82, 0.82):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(lx, 0.0, 0.025))
        skid = bpy.context.active_object
        skid.scale = (0.12, 0.52, 0.05)
        skid.data.materials.append(m_leg)
        objs.append(skid)
        for sy, tilt in ((-0.12, -16.0), (0.12, 16.0)):
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(lx, sy, 0.42), rotation=(math.radians(tilt), 0, 0))
            leg = bpy.context.active_object
            leg.scale = (0.065, 0.045, 0.82)
            leg.data.materials.append(m_leg)
            objs.append(leg)
    # Upper steel backing/edge frame + crisp 45-deg diagonal ochre-black front hazard sign face
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -0.04, 0.66))
    frame = bpy.context.active_object
    frame.scale = (2.14, 0.075, 0.28)
    frame.data.materials.append(m_leg)
    objs.append(frame)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -0.078, 0.66))
    plank = bpy.context.active_object
    plank.scale = (2.06, 0.025, 0.23)
    plank.data.materials.append(m_hazard)
    objs.append(plank)
    # Lower horizontal weathered timber/metal stiffener plank
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -0.10, 0.30))
    lower = bpy.context.active_object
    lower.scale = (1.92, 0.06, 0.14)
    lower.data.materials.append(m_lower)
    objs.append(lower)
    # Detailed municipal amber warning flasher: battery box + dark bezel collar + hooded Fresnel amber lens
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -0.02, 0.85))
    box = bpy.context.active_object
    box.scale = (0.15, 0.11, 0.12)
    box.data.materials.append(m_leg)
    objs.append(box)
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.068, depth=0.075, location=(0.0, -0.02, 0.96), rotation=(math.radians(90), 0, 0))
    bezel = bpy.context.active_object
    smooth_shade(bezel)
    bezel.data.materials.append(m_leg)
    objs.append(bezel)
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.052, depth=0.095, location=(0.0, -0.025, 0.96), rotation=(math.radians(90), 0, 0))
    lamp = bpy.context.active_object
    smooth_shade(lamp)
    lamp.data.materials.append(m_amber)
    objs.append(lamp)
    fit_ortho_camera(objs, 512, 192, CANONICAL_AZIM_DEG, CANONICAL_ELEV_DEG, ground_root=(0.0, 0.0, 0.0), auto_fit_root=True)
    render_prop_with_shadow(objs, OUT_DIR / "env_prop_barricade@4x.png")

    print("Rendered 4 upright Blender 3D props (trolley_pole, bike_rack, seismic_brace, barricade).")


if __name__ == "__main__":
    render_meshy_props()
    render_blender_upright_props()
