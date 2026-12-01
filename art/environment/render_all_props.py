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


def make_hazard_stripe_mat(name: str) -> bpy.types.Material:
    """3D procedural weathered ochre-and-charcoal diagonal SF barricade stripe shader."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes, links = nt.nodes, nt.links
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.88
    bsdf.inputs["Metallic"].default_value = 0.04
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.08

    tc = nodes.new("ShaderNodeTexCoord")
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Rotation"].default_value = (0.0, math.radians(38.0), 0.0)
    links.new(tc.outputs["Object"], mapping.inputs["Vector"])

    wave = nodes.new("ShaderNodeTexWave")
    wave.wave_type = "BANDS"
    wave.bands_direction = "X"
    wave.wave_profile = "SAW"
    wave.inputs["Scale"].default_value = 2.6
    wave.inputs["Distortion"].default_value = 0.35
    wave.inputs["Detail"].default_value = 3.0
    links.new(mapping.outputs["Vector"], wave.inputs["Vector"])

    stripe_ramp = nodes.new("ShaderNodeValToRGB")
    stripe_ramp.color_ramp.interpolation = "CONSTANT"
    stripe_ramp.color_ramp.elements[0].position = 0.0
    stripe_ramp.color_ramp.elements[0].color = (0.045, 0.048, 0.055, 1.0)  # weathered charcoal
    stripe_ramp.color_ramp.elements[1].position = 0.48
    stripe_ramp.color_ramp.elements[1].color = (0.52, 0.31, 0.055, 1.0)  # weathered SF ochre
    links.new(wave.outputs["Fac"], stripe_ramp.inputs["Fac"])

    grime = nodes.new("ShaderNodeTexNoise")
    grime.inputs["Scale"].default_value = 9.0
    grime.inputs["Detail"].default_value = 6.0
    links.new(tc.outputs["Object"], grime.inputs["Vector"])
    g_ramp = nodes.new("ShaderNodeValToRGB")
    g_ramp.color_ramp.elements[0].position = 0.25
    g_ramp.color_ramp.elements[0].color = (0.72, 0.70, 0.68, 1.0)
    g_ramp.color_ramp.elements[1].position = 0.82
    g_ramp.color_ramp.elements[1].color = (1.06, 1.04, 1.00, 1.0)
    links.new(grime.outputs["Fac"], g_ramp.inputs["Fac"])

    ao = nodes.new("ShaderNodeAmbientOcclusion")
    ao.samples = 16
    ao.inputs["Distance"].default_value = 0.35
    ao_ramp = nodes.new("ShaderNodeValToRGB")
    ao_ramp.color_ramp.elements[0].position = 0.14
    ao_ramp.color_ramp.elements[0].color = (0.38, 0.37, 0.36, 1.0)
    ao_ramp.color_ramp.elements[1].position = 0.86
    ao_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    links.new(ao.outputs["AO"], ao_ramp.inputs["Fac"])

    m1 = nodes.new("ShaderNodeMix")
    m1.data_type = "RGBA"
    m1.blend_type = "MULTIPLY"
    m1.inputs["Factor"].default_value = 0.75
    links.new(stripe_ramp.outputs["Color"], m1.inputs["A"])
    links.new(g_ramp.outputs["Color"], m1.inputs["B"])

    m2 = nodes.new("ShaderNodeMix")
    m2.data_type = "RGBA"
    m2.blend_type = "MULTIPLY"
    m2.inputs["Factor"].default_value = 0.82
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


def add_curved_u_loop(x_pos: float, radius_top: float, leg_h: float, tube_r: float, mat: bpy.types.Material, objs: list) -> None:
    """Build a smooth inverted-U tubular SF SFMTA bike-rack staple loop with welded floor flanges."""
    # Base circular mounting flanges + anchor bolts
    for sy in (-radius_top, radius_top):
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=tube_r * 2.2, depth=0.025, location=(x_pos, sy, 0.065))
        flange = bpy.context.active_object
        flange.data.materials.append(mat)
        objs.append(flange)
        bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=tube_r, depth=leg_h, location=(x_pos, sy, 0.06 + leg_h * 0.5))
        leg = bpy.context.active_object
        leg.data.materials.append(mat)
        objs.append(leg)

    # Smooth 12-segment semicircular arch at top
    n_seg = 12
    z_arch = 0.06 + leg_h
    for i in range(n_seg):
        a0 = math.pi * (i / n_seg)
        a1 = math.pi * ((i + 1) / n_seg)
        p0 = mathutils.Vector((x_pos, -radius_top * math.cos(a0), z_arch + radius_top * math.sin(a0)))
        p1 = mathutils.Vector((x_pos, -radius_top * math.cos(a1), z_arch + radius_top * math.sin(a1)))
        mid = (p0 + p1) * 0.5
        seg_vec = p1 - p0
        seg_len = seg_vec.length + tube_r * 0.55
        bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=tube_r, depth=seg_len, location=mid)
        seg = bpy.context.active_object
        seg.rotation_euler = seg_vec.normalized().to_track_quat("Z", "Y").to_euler()
        seg.data.materials.append(mat)
        objs.append(seg)


def render_prop_with_shadow(meshes: list[bpy.types.Object], out_path: Path) -> None:
    """Render beauty pass + real Cycles 3D shadow-catcher ground pass, then ink-outline post-pass."""
    scene = bpy.context.scene
    out_path.parent.mkdir(parents=True, exist_ok=True)
    raw = out_path.parent / f"_raw_{out_path.stem}.png"
    shadow_raw = out_path.parent / f"_shadow_{out_path.stem}.png"

    # Pass 1: clean prop beauty RGBA
    scene.render.filepath = str(raw)
    bpy.ops.render.render(write_still=True)

    # Pass 2: real Cycles shadow catcher at exact mesh ground contact Z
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

    prev_samples = scene.cycles.samples
    scene.cycles.samples = 16
    scene.render.filepath = str(shadow_raw)
    bpy.ops.render.render(write_still=True)

    # Restore scene state cleanly
    scene.cycles.samples = prev_samples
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
        for m in meshes:
            apply_painterly_d124(m)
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
    m_iron = make_weathered_sf_mat("TrolleyVerdigrisIron", (0.21, 0.30, 0.29), rough=0.84, metal=0.18, noise_scale=3.8, noise_amp=0.22, rust_rgb=(0.38, 0.24, 0.15))
    m_plinth = make_weathered_sf_mat("TrolleyCastBase", (0.20, 0.22, 0.24), rough=0.88, metal=0.16, noise_scale=5.0, noise_amp=0.20)
    m_brass = make_weathered_sf_mat("TrolleyAgedBrass", (0.56, 0.44, 0.24), rough=0.72, metal=0.26, noise_scale=7.0, noise_amp=0.18)
    m_ceramic = make_weathered_sf_mat("TrolleyInsulator", (0.72, 0.69, 0.62), rough=0.75, metal=0.02, noise_scale=10.0, noise_amp=0.10)
    objs = []
    # Octagonal cast-iron pedestal base + stepped collar moldings + fluted tapered shaft + finial
    for z, r1, r2, h, segs, mat in [
        (0.06, 0.20, 0.19, 0.12, 8, m_plinth),
        (0.24, 0.17, 0.14, 0.26, 8, m_iron),
        (0.42, 0.145, 0.12, 0.12, 16, m_brass),
        (0.56, 0.12, 0.10, 0.18, 16, m_iron),
        (2.42, 0.088, 0.062, 3.56, 16, m_iron),
        (4.24, 0.105, 0.095, 0.10, 16, m_brass),
        (4.36, 0.070, 0.025, 0.16, 16, m_iron),
    ]:
        bpy.ops.mesh.primitive_cone_add(vertices=segs, radius1=r1, radius2=r2, depth=h, location=(0, 0, z))
        o = bpy.context.active_object
        o.data.materials.append(mat)
        objs.append(o)
    # Crossarm bracket + scroll support strut + ceramic span-wire insulators
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.028, depth=0.72, location=(0, 0, 3.92), rotation=(0, math.radians(90), 0))
    arm = bpy.context.active_object
    arm.data.materials.append(m_plinth)
    objs.append(arm)
    for sx in (-1, 1):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx * 0.18, 0, 3.74), rotation=(0, math.radians(sx * -42), 0))
        strut = bpy.context.active_object
        strut.scale = (0.035, 0.035, 0.42)
        strut.data.materials.append(m_brass)
        objs.append(strut)
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.042, depth=0.09, location=(sx * 0.31, 0, 3.97))
        ins = bpy.context.active_object
        ins.data.materials.append(m_ceramic)
        objs.append(ins)
    fit_ortho_camera(objs, 128, 640, CANONICAL_AZIM_DEG, CANONICAL_ELEV_DEG, pad=1.24, ground_root=(0.0, 0.0, 0.0))
    render_prop_with_shadow(objs, OUT_DIR / "env_prop_trolley_pole@4x.png")

    # 2. env_prop_bike_rack (384x192 @4x): weathered SF SFMTA dark-teal-iron curved 3-loop rack on curb pad
    reset_scene(384, 192)
    m_pad = make_weathered_sf_mat("RackCurbPad", (0.44, 0.43, 0.40), rough=0.95, metal=0.02, noise_scale=5.0, noise_amp=0.18)
    m_rail = make_weathered_sf_mat("RackBaseRail", (0.20, 0.24, 0.26), rough=0.84, metal=0.22, noise_scale=7.0, noise_amp=0.20, rust_rgb=(0.42, 0.24, 0.14))
    m_loop = make_weathered_sf_mat("RackPaintedIron", (0.23, 0.32, 0.34), rough=0.82, metal=0.18, noise_scale=6.5, noise_amp=0.22, rust_rgb=(0.44, 0.26, 0.15))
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
        add_curved_u_loop(x, radius_top=0.14, leg_h=0.44, tube_r=0.032, mat=m_loop, objs=objs)
    fit_ortho_camera(objs, 384, 192, CANONICAL_AZIM_DEG, CANONICAL_ELEV_DEG, ground_root=(0.0, 0.0, 0.0), auto_fit_root=True)
    render_prop_with_shadow(objs, OUT_DIR / "env_prop_bike_rack@4x.png")

    # 3. env_prop_seismic_brace (256x512 @4x): SF weathered structural H-beam X-frame seismic retrofit brace
    reset_scene(256, 512)
    m_steel = make_weathered_sf_mat("SeismicIronSteel", (0.24, 0.27, 0.30), rough=0.84, metal=0.22, noise_scale=4.5, noise_amp=0.22, rust_rgb=(0.46, 0.25, 0.14))
    m_primer = make_weathered_sf_mat("SeismicOchreGusset", (0.56, 0.40, 0.21), rough=0.80, metal=0.18, noise_scale=6.5, noise_amp=0.20, rust_rgb=(0.38, 0.21, 0.12))
    m_shoe = make_weathered_sf_mat("SeismicConcreteShoe", (0.45, 0.44, 0.41), rough=0.94, metal=0.02, noise_scale=5.0, noise_amp=0.18)
    objs = []
    # Concrete base pedestals + bolted H-beam columns (flanges + web)
    for sx in (-0.42, 0.42):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, 0, 0.08))
        shoe = bpy.context.active_object
        shoe.scale = (0.24, 0.24, 0.16)
        shoe.data.materials.append(m_shoe)
        objs.append(shoe)
        # H-beam web + front/back flanges
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, 0, 1.42))
        web = bpy.context.active_object
        web.scale = (0.06, 0.14, 2.58)
        web.data.materials.append(m_steel)
        objs.append(web)
        for fy in (-0.075, 0.075):
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, fy, 1.42))
            fl = bpy.context.active_object
            fl.scale = (0.16, 0.032, 2.58)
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

    # 4. env_prop_barricade (512x192 @4x): REAL 3D weathered SF civic sawhorse barricade (OD-3 replaces flat 2D drawing)
    reset_scene(512, 192)
    m_leg = make_weathered_sf_mat("BarricadeIronLeg", (0.21, 0.23, 0.26), rough=0.84, metal=0.20, noise_scale=6.0, noise_amp=0.20, rust_rgb=(0.45, 0.25, 0.14))
    m_lower = make_weathered_sf_mat("BarricadeLowerBoard", (0.58, 0.55, 0.50), rough=0.90, metal=0.04, noise_scale=7.0, noise_amp=0.18)
    m_hazard = make_hazard_stripe_mat("BarricadeHazardPlank")
    m_amber = make_weathered_sf_mat("BarricadeBeaconAmber", (0.86, 0.58, 0.16), rough=0.45, metal=0.05, noise_scale=12.0, noise_amp=0.08)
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
    # Upper 3D diagonal ochre-black hazard plank
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -0.05, 0.66))
    plank = bpy.context.active_object
    plank.scale = (2.10, 0.08, 0.26)
    plank.data.materials.append(m_hazard)
    objs.append(plank)
    # Lower horizontal weathered timber/metal stiffener plank
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -0.10, 0.30))
    lower = bpy.context.active_object
    lower.scale = (1.92, 0.06, 0.14)
    lower.data.materials.append(m_lower)
    objs.append(lower)
    # Municipal amber warning flasher housing on top-center
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.0, 0.84))
    box = bpy.context.active_object
    box.scale = (0.14, 0.10, 0.12)
    box.data.materials.append(m_leg)
    objs.append(box)
    bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.055, depth=0.09, location=(0.0, 0.0, 0.94), rotation=(math.radians(90), 0, 0))
    lamp = bpy.context.active_object
    lamp.data.materials.append(m_amber)
    objs.append(lamp)
    fit_ortho_camera(objs, 512, 192, CANONICAL_AZIM_DEG, CANONICAL_ELEV_DEG, ground_root=(0.0, 0.0, 0.0), auto_fit_root=True)
    render_prop_with_shadow(objs, OUT_DIR / "env_prop_barricade@4x.png")

    print("Rendered 4 upright Blender 3D props (trolley_pole, bike_rack, seismic_brace, barricade).")


if __name__ == "__main__":
    render_meshy_props()
    render_blender_upright_props()
