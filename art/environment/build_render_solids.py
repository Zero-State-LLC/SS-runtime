#!/usr/bin/env python3
"""Build and render all 14 D-133 / OD-3 San Francisco buildings & civic solids (env_solid_01..14) in Blender 4.2.5 LTS."""
from __future__ import annotations

import json
import math
import subprocess
from pathlib import Path
import bpy
import mathutils
import numpy as np

REPO_ROOT = Path(__file__).resolve().parents[2]
ARENA_PRES = REPO_ROOT / "Sources/SurveillanceCore/Resources/contracts/arena-presentation-001.json"
ARENA_GEO = REPO_ROOT / "Sources/SurveillanceCore/Resources/contracts/civic-seam-arena-005.json"
POSTPASS = Path(__file__).resolve().parent / "postpass_env.py"
OUT_DIR = REPO_ROOT / "art/environment/candidates"
COS30 = math.cos(math.radians(30.0))


def reset_scene(w: int, h: int) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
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

    world = bpy.data.worlds.new("CivicEnvWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.34, 0.36, 0.39, 1.0)
    bg.inputs["Strength"].default_value = 0.65

    sun = bpy.data.lights.new("EnvKeySun", type="SUN")
    sun.energy = 1.85
    sun.angle = math.radians(16.0)
    sun.color = (1.0, 0.96, 0.90)
    sun_obj = bpy.data.objects.new("EnvKeySun", sun)
    bpy.context.collection.objects.link(sun_obj)
    sun_obj.rotation_euler = (math.radians(44.0), math.radians(24.0), math.radians(-115.0))

    fill = bpy.data.lights.new("EnvCoolFill", type="SUN")
    fill.energy = 0.45
    fill.angle = math.radians(30.0)
    fill.color = (0.72, 0.82, 0.94)
    fill_obj = bpy.data.objects.new("EnvCoolFill", fill)
    bpy.context.collection.objects.link(fill_obj)
    fill_obj.rotation_euler = (math.radians(52.0), math.radians(-18.0), math.radians(45.0))


def make_mat(name: str, srgb: tuple[float, float, float], rough=0.92, metal=0.02, noise_scale=0.055, noise_amp=0.20, ao_dist=22.0) -> bpy.types.Material:
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    rgba = tuple(pow(max(0.0, min(1.0, c)), 2.2) for c in srgb)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes, links = nt.nodes, nt.links
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.08

    geom = nodes.new("ShaderNodeNewGeometry")
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = noise_scale
    noise.inputs["Detail"].default_value = 7.0
    noise.inputs["Roughness"].default_value = 0.70
    links.new(geom.outputs["Position"], noise.inputs["Vector"])

    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.25
    lo = tuple(max(0.0, c * (1.0 - noise_amp)) for c in rgba) + (1.0,)
    hi = tuple(min(1.0, c * (1.0 + noise_amp)) for c in rgba) + (1.0,)
    ramp.color_ramp.elements[0].color = lo
    ramp.color_ramp.elements[1].position = 0.78
    ramp.color_ramp.elements[1].color = hi
    links.new(noise.outputs["Fac"], ramp.inputs["Fac"])

    ao = nodes.new("ShaderNodeAmbientOcclusion")
    ao.samples = 16
    ao.inputs["Distance"].default_value = ao_dist
    ao_ramp = nodes.new("ShaderNodeValToRGB")
    ao_ramp.color_ramp.elements[0].position = 0.12
    ao_ramp.color_ramp.elements[0].color = (0.42, 0.41, 0.40, 1.0)
    ao_ramp.color_ramp.elements[1].position = 0.85
    ao_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    links.new(ao.outputs["AO"], ao_ramp.inputs["Fac"])

    mix = nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 0.82
    links.new(ramp.outputs["Color"], mix.inputs["A"])
    links.new(ao_ramp.outputs["Color"], mix.inputs["B"])
    links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    return mat


def add_box(cx: float, cy: float, cz: float, sx: float, sy: float, sz: float, mat: bpy.types.Material) -> bpy.types.Object:
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx, cy, cz))
    obj = bpy.context.active_object
    obj.scale = (sx, sy, sz)
    obj.data.materials.append(mat)
    return obj


def add_cyl(cx: float, cy: float, cz: float, r: float, h: float, mat: bpy.types.Material, segs=16) -> bpy.types.Object:
    bpy.ops.mesh.primitive_cylinder_add(vertices=segs, radius=r, depth=h, location=(cx, cy, cz))
    obj = bpy.context.active_object
    obj.data.materials.append(mat)
    return obj


def add_facade_windows(
    hx: float, hy: float, z0: float, z1: float, floors: int,
    m_frame: bpy.types.Material, m_glass: bpy.types.Material, m_sill: bpy.types.Material,
    bay_windows: bool = False, warm_lit: bool = False,
) -> None:
    """Place recessed 3D windows / SF bay windows on both visible isometric faces (-X and -Y)."""
    m_lit = make_mat("WinWarm", (0.62, 0.49, 0.31), rough=0.55, noise_amp=0.06) if warm_lit else m_glass
    fh = (z1 - z0) / max(floors, 1)
    nx = max(1, int((2 * hx - 20) // 34))
    step_x = (2 * hx - 20) / nx
    for fl in range(floors):
        zc = z0 + (fl + 0.52) * fh
        wh = fh * 0.56
        for ix in range(nx):
            xc = -hx + 10 + (ix + 0.5) * step_x
            ww = min(20.0, step_x * 0.58)
            gmat = m_lit if (warm_lit and (ix + fl * 3) % 4 == 0) else m_glass
            if bay_windows and fl >= 1 and step_x >= 32:
                add_box(xc, -hy - 3.5, zc, ww + 6.0, 7.0, wh + 4.0, m_frame)
                add_box(xc, -hy - 6.8, zc, ww, 1.4, wh - 2.0, gmat)
                add_box(xc, -hy - 4.0, zc - wh * 0.5 - 2.5, ww + 8.0, 8.5, 2.8, m_sill)
            else:
                add_box(xc, -hy - 0.8, zc, ww + 3.2, 2.2, wh + 2.6, m_frame)
                add_box(xc, -hy - 1.6, zc, ww, 1.2, wh, gmat)
                add_box(xc, -hy - 1.8, zc - wh * 0.5 - 1.5, ww + 5.0, 3.6, 2.4, m_sill)

    ny = max(1, int((2 * hy - 20) // 34))
    step_y = (2 * hy - 20) / ny
    for fl in range(floors):
        zc = z0 + (fl + 0.52) * fh
        wh = fh * 0.56
        for iy in range(ny):
            yc = -hy + 10 + (iy + 0.5) * step_y
            ww = min(20.0, step_y * 0.58)
            gmat = m_lit if (warm_lit and (iy + fl * 2 + 1) % 4 == 0) else m_glass
            if bay_windows and fl >= 1 and step_y >= 32:
                add_box(-hx - 3.5, yc, zc, 7.0, ww + 6.0, wh + 4.0, m_frame)
                add_box(-hx - 6.8, yc, zc, 1.4, ww, wh - 2.0, gmat)
                add_box(-hx - 4.0, yc, zc - wh * 0.5 - 2.5, 8.5, ww + 8.0, 2.8, m_sill)
            else:
                add_box(-hx - 0.8, yc, zc, 2.2, ww + 3.2, wh + 2.6, m_frame)
                add_box(-hx - 1.6, yc, zc, 1.2, ww, wh, gmat)
                add_box(-hx - 1.8, yc, zc - wh * 0.5 - 1.5, 3.6, ww + 5.0, 2.4, m_sill)


def add_rooftop_details(hx: float, hy: float, z_top: float, m_parapet: bpy.types.Material, m_roof: bpy.types.Material, m_metal: bpy.types.Material, style: str) -> None:
    """Recessed slate roof deck + non-overlapping perimeter parapet walls + raised corner stone piers.

    OD-3 fix: East/west parapet bars are trimmed strictly between the north/south
    bars so no two coplanar parapet faces overlap at the corners (eliminating the
    Cycles Z-fighting black-square corner artifact).
    """
    pt = 6.5
    ph = 9.0
    add_box(0, 0, z_top + 1.5, 2 * hx - 2 * pt - 0.4, 2 * hy - 2 * pt - 0.4, 3.0, m_roof)
    # Non-overlapping perimeter parapet walls
    add_box(0, -hy + pt * 0.5, z_top + ph * 0.5, 2 * hx - 2 * pt - 0.4, pt, ph, m_parapet)
    add_box(0, hy - pt * 0.5, z_top + ph * 0.5, 2 * hx - 2 * pt - 0.4, pt, ph, m_parapet)
    add_box(-hx + pt * 0.5, 0, z_top + ph * 0.5, pt, 2 * hy - 2 * pt - 0.4, ph, m_parapet)
    add_box(hx - pt * 0.5, 0, z_top + ph * 0.5, pt, 2 * hy - 2 * pt - 0.4, ph, m_parapet)
    # Four distinct stone corner parapet piers (slightly taller -> crisp SF cornice corners, zero Z-fighting)
    pier_h = ph + 2.4
    for sx in (-1, 1):
        for sy in (-1, 1):
            add_box(sx * (hx - pt * 0.5), sy * (hy - pt * 0.5), z_top + pier_h * 0.5, pt + 0.6, pt + 0.6, pier_h, m_parapet)
    # Ornate projecting cornice band strictly below z_top
    add_box(0, 0, z_top - 2.6, 2 * hx + 6.0, 2 * hy + 6.0, 4.8, m_parapet)

    if min(hx, hy) >= 48:
        add_box(hx * 0.15, -hy * 0.12, z_top + 12.0, min(58.0, hx * 0.72), min(72.0, hy * 0.55), 18.0, m_metal)
        add_box(-hx * 0.25, hy * 0.22, z_top + 9.0, min(32.0, hx * 0.45), min(32.0, hy * 0.35), 12.0, m_parapet)
        if style in ("somaBrickWarehouse", "somaLoadingAnnex"):
            m_wood = make_mat("TankWood", (0.36, 0.29, 0.23), rough=0.92)
            add_cyl(-hx * 0.28, -hy * 0.25, z_top + 20.0, 14.0, 22.0, m_wood, 18)
            add_cyl(-hx * 0.28, -hy * 0.25, z_top + 33.0, 15.5, 4.0, m_metal, 18)


def build_solid(style: str, hx: float, hy: float, wh_3d: float, asset_id: str = "") -> None:
    m_slate = make_mat("RoofSlate", (0.23, 0.25, 0.28), rough=0.94)
    m_dark_metal = make_mat("DarkMetal", (0.20, 0.22, 0.25), rough=0.78, metal=0.22)
    m_verdigris = make_mat("SFVerdigrisIron", (0.25, 0.35, 0.34), rough=0.80, metal=0.24, noise_amp=0.14)
    m_glass = make_mat("CivicGlass", (0.24, 0.31, 0.36), rough=0.38, metal=0.12)
    m_warm_lamp = make_mat("WarmLampGlass", (0.86, 0.72, 0.44), rough=0.45, noise_amp=0.06)
    m_concrete = make_mat("SFConcrete", (0.50, 0.49, 0.46), rough=0.95, noise_scale=0.18, noise_amp=0.18)
    m_basalt = make_mat("SFBasaltPlinth", (0.29, 0.30, 0.32), rough=0.94, noise_scale=0.20, noise_amp=0.16)
    m_stone_trim = make_mat("SFStoneTrim", (0.63, 0.60, 0.55), rough=0.92, noise_scale=0.16, noise_amp=0.14)
    m_terracotta = make_mat("SFTerracottaAccent", (0.49, 0.31, 0.24), rough=0.92, noise_scale=0.20, noise_amp=0.16)
    m_cedar = make_mat("SFCedarWood", (0.46, 0.32, 0.21), rough=0.88, noise_scale=0.26, noise_amp=0.16)
    m_brass = make_mat("SFBrass", (0.58, 0.46, 0.26), rough=0.68, metal=0.35)
    m_muni_blue = make_mat("SFMuniTeal", (0.22, 0.39, 0.45), rough=0.84, noise_amp=0.12)
    is_b = asset_id.endswith("_b") or asset_id.endswith("_east")

    if style == "victorianCommercial":
        m_wall = make_mat("VicOchre", (0.62, 0.48, 0.33), rough=0.92, noise_amp=0.12)
        m_base = make_mat("VicStorefront", (0.26, 0.28, 0.31), rough=0.88)
        m_trim = make_mat("VicCream", (0.72, 0.67, 0.58), rough=0.90)
        m_awn = make_mat("VicAwning", (0.26, 0.37, 0.34), rough=0.92)
        base_h = wh_3d * 0.24
        add_box(0, 0, base_h * 0.5, 2 * hx, 2 * hy, base_h, m_base)
        add_box(0, 0, base_h + (wh_3d - base_h) * 0.5, 2 * hx, 2 * hy, wh_3d - base_h, m_wall)
        add_box(0, 0, base_h, 2 * hx + 5.0, 2 * hy + 5.0, 5.0, m_trim)
        add_box(-hx - 4.0, 0, base_h - 6.0, 8.0, 2 * hy - 16.0, 6.0, m_awn)
        add_box(0, -hy - 4.0, base_h - 6.0, 2 * hx - 16.0, 8.0, 6.0, m_awn)
        add_facade_windows(hx, hy, base_h + 6.0, wh_3d - 10.0, 3, m_trim, m_glass, m_stone_trim, bay_windows=True, warm_lit=True)
        add_rooftop_details(hx, hy, wh_3d, m_trim, m_slate, m_dark_metal, style)

    elif style == "edwardianApartment":
        m_wall = make_mat("EdwCream", (0.68, 0.63, 0.54), rough=0.92, noise_amp=0.10)
        m_base = make_mat("EdwBase", (0.48, 0.46, 0.43), rough=0.94)
        m_trim = make_mat("EdwTrim", (0.76, 0.72, 0.65), rough=0.90)
        base_h = wh_3d * 0.22
        add_box(0, 0, base_h * 0.5, 2 * hx, 2 * hy, base_h, m_base)
        add_box(0, 0, base_h + (wh_3d - base_h) * 0.5, 2 * hx, 2 * hy, wh_3d - base_h, m_wall)
        add_box(0, 0, base_h, 2 * hx + 4.5, 2 * hy + 4.5, 4.5, m_trim)
        add_facade_windows(hx, hy, base_h + 6.0, wh_3d - 10.0, 3, m_dark_metal, m_glass, m_trim, bay_windows=True, warm_lit=True)
        add_rooftop_details(hx, hy, wh_3d, m_trim, m_slate, m_dark_metal, style)

    elif style == "beauxArtsTransitKiosk":
        m_stone = make_mat("BeauxStone", (0.64, 0.61, 0.55), rough=0.92)
        m_copper = make_mat("VerdigrisCopper", (0.33, 0.49, 0.45), rough=0.82, metal=0.18)
        base_h = wh_3d * 0.26
        add_box(0, 0, base_h * 0.5, 2 * hx, 2 * hy, base_h, m_basalt)
        add_box(0, 0, base_h + (wh_3d * 0.56) * 0.5, 2 * hx - 4.0, 2 * hy - 4.0, wh_3d * 0.56, m_stone)
        add_facade_windows(hx - 2.0, hy - 2.0, base_h + 4.0, base_h + wh_3d * 0.54, 2, m_dark_metal, m_glass, m_stone_trim, bay_windows=False, warm_lit=True)
        z_roof = base_h + wh_3d * 0.56
        add_box(0, 0, z_roof + 4.0, 2 * hx + 6.0, 2 * hy + 6.0, 8.0, m_copper)
        add_box(0, 0, z_roof + 14.0, 2 * hx * 0.78, 2 * hy * 0.78, 12.0, m_copper)
        add_box(0, 0, z_roof + 24.0, 2 * hx * 0.36, 2 * hy * 0.36, 10.0, m_brass)

    elif style == "classicalCivic":
        m_granite = make_mat("CivicLimestone", (0.67, 0.65, 0.61), rough=0.92, noise_amp=0.08)
        m_plinth = make_mat("CivicPlinth", (0.46, 0.46, 0.45), rough=0.94)
        base_h = wh_3d * 0.20
        add_box(0, 0, base_h * 0.5, 2 * hx, 2 * hy, base_h, m_plinth)
        add_box(0, 0, base_h + (wh_3d - base_h) * 0.5, 2 * hx, 2 * hy, wh_3d - base_h, m_granite)
        for y in np.linspace(-hy + 14, hy - 14, 7):
            add_box(-hx - 2.0, float(y), base_h + (wh_3d - base_h) * 0.5, 4.5, 7.0, wh_3d - base_h - 1.0, m_stone_trim)
        for x in np.linspace(-hx + 14, hx - 14, 4):
            add_box(float(x), -hy - 2.0, base_h + (wh_3d - base_h) * 0.5, 7.0, 4.5, wh_3d - base_h - 1.0, m_stone_trim)
        add_facade_windows(hx, hy, base_h + 8.0, wh_3d - 12.0, 3, m_dark_metal, m_glass, m_stone_trim, bay_windows=False, warm_lit=False)
        add_rooftop_details(hx, hy, wh_3d, m_stone_trim, m_slate, m_dark_metal, style)

    elif style in ("somaBrickWarehouse", "somaLoadingAnnex"):
        m_brick = make_mat("SomaBrick", (0.46, 0.28, 0.23), rough=0.94, noise_scale=0.22, noise_amp=0.14)
        m_base = make_mat("SomaConcreteBase", (0.36, 0.36, 0.35), rough=0.95)
        base_h = wh_3d * 0.22
        add_box(0, 0, base_h * 0.5, 2 * hx, 2 * hy, base_h, m_base)
        add_box(0, 0, base_h + (wh_3d - base_h) * 0.5, 2 * hx, 2 * hy, wh_3d - base_h, m_brick)
        for y in np.linspace(-hy + 12, hy - 12, 6):
            add_box(-hx - 2.0, float(y), base_h + (wh_3d - base_h) * 0.5, 4.0, 6.5, wh_3d - base_h - 1.0, m_brick)
        add_box(-hx - 1.5, 0.0, base_h * 0.45, 3.0, min(64.0, hy * 0.6), base_h * 0.82, m_dark_metal)
        add_facade_windows(hx, hy, base_h + 8.0, wh_3d - 12.0, 3, m_dark_metal, m_glass, m_concrete, bay_windows=False, warm_lit=True)
        add_rooftop_details(hx, hy, wh_3d, m_concrete, m_slate, m_dark_metal, style)

    elif style == "civicGraniteDais":
        # OD-3: Three-tier SF civic granite terrace + bronze monument plinth + 4 corner lamp bollards
        add_box(0, 0, wh_3d * 0.16, 2 * hx, 2 * hy, wh_3d * 0.32, m_basalt)
        add_box(0, 0, wh_3d * 0.48, 2 * hx - 8.0, 2 * hy - 8.0, wh_3d * 0.32, m_concrete)
        add_box(0, 0, wh_3d * 0.78, 2 * hx - 20.0, 2 * hy - 20.0, wh_3d * 0.28, m_stone_trim)
        # Central stepped civic monument pedestal + bronze civic relief plaque
        add_box(0, 0, wh_3d * 0.98, 54.0, 40.0, 10.0, m_basalt)
        add_box(0, 0, wh_3d * 1.12, 42.0, 30.0, 14.0, m_brass)
        add_box(0, 0, wh_3d * 1.24, 30.0, 20.0, 6.0, m_verdigris)
        # 4 corner cast-iron bollards with warm civic lantern tops
        for sx in (-1, 1):
            for sy in (-1, 1):
                bx, by = sx * (hx - 12.0), sy * (hy - 12.0)
                add_cyl(bx, by, wh_3d * 0.88, 5.2, 16.0, m_verdigris, 14)
                add_cyl(bx, by, wh_3d * 1.02, 4.0, 5.5, m_warm_lamp, 14)
                add_cyl(bx, by, wh_3d * 1.08, 5.4, 2.5, m_dark_metal, 14)

    elif style == "somaConcreteDivider":
        # OD-3: Rich SoMa transit-industrial utility structure (replaces plain beige box)
        plinth_h = max(12.0, wh_3d * 0.18)
        body_h = wh_3d * 0.74
        add_box(0, 0, plinth_h * 0.5, 2 * hx, 2 * hy, plinth_h, m_basalt)
        add_box(0, 0, plinth_h + body_h * 0.5, 2 * hx - 3.0, 2 * hy - 3.0, body_h, m_concrete)
        # Stepped coping cornice + recessed slate service deck
        add_box(0, 0, plinth_h + body_h + 3.0, 2 * hx + 3.5, 2 * hy + 3.5, 6.0, m_stone_trim)
        add_box(0, 0, plinth_h + body_h + 6.8, 2 * hx - 12.0, 2 * hy - 12.0, 2.0, m_slate)
        # Terracotta masonry infill panels + cast-iron ventilation louvers + I-beam pilasters on -X face
        n_bays = 5
        ys = np.linspace(-hy + 16.0, hy - 16.0, n_bays + 1)
        for y in ys:
            add_box(-hx - 1.5, float(y), plinth_h + body_h * 0.5, 5.5, 7.5, body_h - 1.0, m_stone_trim)
            add_box(-hx - 3.8, float(y), plinth_h + body_h * 0.5, 2.0, 4.2, body_h - 3.0, m_dark_metal)
        for i in range(n_bays):
            ym = 0.5 * (float(ys[i]) + float(ys[i + 1]))
            bw = (float(ys[i + 1]) - float(ys[i])) - 10.0
            add_box(-hx - 0.6, ym, plinth_h + body_h * 0.52, 2.2, bw, body_h * 0.72, m_terracotta)
            # Recessed dark cast-iron louver grille inside each bay
            add_box(-hx - 1.5, ym, plinth_h + body_h * 0.62, 1.8, bw * 0.72, body_h * 0.34, m_dark_metal)
            add_box(-hx - 2.0, ym, plinth_h + body_h * 0.24, 2.2, bw * 0.76, 3.2, m_stone_trim)
        # Detailed -Y end facade: bolted utility access doors + brass nameplate + transom grille
        add_box(0, -hy - 0.8, plinth_h + body_h * 0.44, min(2 * hx * 0.62, 62.0), 3.0, body_h * 0.68, m_verdigris)
        add_box(0, -hy - 2.2, plinth_h + body_h * 0.44, 2.2, 1.8, body_h * 0.64, m_dark_metal)
        add_box(0, -hy - 1.6, plinth_h + body_h * 0.84, min(2 * hx * 0.68, 68.0), 2.8, 7.5, m_brass)
        # Rooftop HVAC housing + bolted steel safety handrail
        add_box(0, -hy * 0.35, plinth_h + body_h + 12.5, min(2 * hx * 0.52, 42.0), min(2 * hy * 0.22, 46.0), 10.0, m_verdigris)
        add_box(0, hy * 0.28, plinth_h + body_h + 11.0, min(2 * hx * 0.46, 36.0), min(2 * hy * 0.20, 38.0), 7.5, m_dark_metal)
        add_box(-hx + 8.0, 0, plinth_h + body_h + 13.0, 3.2, 2 * hy - 18.0, 3.2, m_dark_metal)
        for y in np.linspace(-hy + 12.0, hy - 12.0, 6):
            add_cyl(-hx + 8.0, float(y), plinth_h + body_h + 9.5, 2.0, 7.5, m_dark_metal, 10)

    elif style == "transitBoardingIsland":
        # OD-3: Authentic SF Muni granite boarding platform with bench, tactile strip, guardrail & route sign/kiosk
        m_yellow = make_mat("TactileYellow", (0.74, 0.57, 0.22), rough=0.88, noise_amp=0.10)
        plinth_h = max(10.0, wh_3d * 0.24)
        deck_h = wh_3d * 0.68
        # Dark basalt curb plinth + recessed expansion shadow + scored granite deck
        add_box(0, 0, plinth_h * 0.5, 2 * hx, 2 * hy, plinth_h, m_basalt)
        add_box(0, 0, plinth_h + deck_h * 0.5, 2 * hx - 3.0, 2 * hy - 3.0, deck_h, m_concrete)
        add_box(0, 0, plinth_h + deck_h + 2.5, 2 * hx + 2.0, 2 * hy + 2.0, 5.0, m_stone_trim)
        z_deck = plinth_h + deck_h + 5.0
        # Recessed dark platform paver border + textured yellow tactile strip along boarding edge (-X)
        add_box(4.0, 0, z_deck + 0.8, 2 * hx - 22.0, 2 * hy - 16.0, 1.6, m_slate)
        add_box(-hx + 8.0, 0, z_deck + 1.4, 9.5, 2 * hy - 10.0, 2.8, m_yellow)
        # Stepped SF granite curb coping & subtle concrete expansion pilasters on -X and -Y walls
        # (replaces dark wall squares that previously read like miniature basement windows, B5).
        add_box(0, 0, plinth_h + 1.2, 2 * hx + 1.0, 2 * hy + 1.0, 2.4, m_stone_trim)
        for y in np.linspace(-hy + 18.0, hy - 18.0, 4):
            add_box(-hx - 0.8, float(y), plinth_h + deck_h * 0.5, 2.0, 4.2, deck_h - 1.5, m_stone_trim)
        for x in np.linspace(-hx + 18.0, hx - 18.0, 3):
            add_box(float(x), -hy - 0.8, plinth_h + deck_h * 0.5, 4.2, 2.0, deck_h - 1.5, m_stone_trim)
        # Rear cast-iron Muni safety guardrail with brass caps
        add_box(hx - 10.0, 0, z_deck + 11.5, 3.6, 2 * hy - 20.0, 3.4, m_verdigris)
        add_box(hx - 10.0, 0, z_deck + 6.5, 2.4, 2 * hy - 20.0, 2.2, m_dark_metal)
        for y in np.linspace(-hy + 14.0, hy - 14.0, 4):
            add_cyl(hx - 10.0, float(y), z_deck + 6.0, 2.4, 12.0, m_dark_metal, 10)
            add_cyl(hx - 10.0, float(y), z_deck + 13.5, 2.8, 2.2, m_brass, 10)
        # Cedar & cast-iron transit waiting bench on deck (clean backrest-seat joint, wide clearance from kiosk)
        bench_len = min(40.0, hy * 0.56)
        bench_y = -hy * 0.30 if not is_b else hy * 0.32
        add_box(6.0, bench_y, z_deck + 5.0, 18.0, bench_len, 4.4, m_cedar)
        add_box(12.6, bench_y, z_deck + 9.4, 4.2, bench_len - 1.0, 9.6, m_cedar)
        for by_off in (-bench_len * 0.34, bench_len * 0.34):
            add_box(6.0, bench_y + by_off, z_deck + 2.5, 16.0, 3.4, 5.2, m_dark_metal)
        # Variant A vs Variant B storytelling focal piece (wide walkway separation, zero clipping)
        if not is_b:
            # Classic SF Muni route sign pylon + illuminated schedule box
            add_cyl(-4.0, hy * 0.42, z_deck + 16.0, 3.0, 32.0, m_verdigris, 16)
            add_box(-4.0, hy * 0.42, z_deck + 27.0, 18.0, 6.0, 13.0, m_muni_blue)
            add_box(-4.0, hy * 0.42 - 3.2, z_deck + 27.0, 14.0, 1.2, 8.0, m_warm_lamp)
        else:
            # Municipal Clipper fare validator & transit map pedestal (shifted clear of bench)
            add_box(-4.0, -hy * 0.44, z_deck + 11.0, 13.0, 14.0, 22.0, m_verdigris)
            add_box(-4.0, -hy * 0.44, z_deck + 23.0, 15.0, 16.0, 3.5, m_brass)
            add_box(-10.8, -hy * 0.44, z_deck + 13.5, 1.5, 10.0, 11.0, m_muni_blue)

    elif style == "decoCourtPylon":
        # OD-3: Sculpted Art Deco SF Civic Center limestone & bronze monolith
        m_deco = make_mat("DecoStone", (0.62, 0.58, 0.52), rough=0.90, noise_amp=0.12)
        add_box(0, 0, wh_3d * 0.12, 2 * hx, 2 * hy, wh_3d * 0.24, m_basalt)
        add_box(0, 0, wh_3d * 0.26, 2 * hx - 3.0, 2 * hy - 3.0, 5.0, m_stone_trim)
        add_box(0, 0, wh_3d * 0.56, 2 * hx - 8.0, 2 * hy - 8.0, wh_3d * 0.62, m_deco)
        # Deep Art Deco fluted limestone fins + recessed dark bronze channels on BOTH visible faces
        for y in np.linspace(-hy + 12, hy - 12, 7):
            add_box(-hx + 2.0, float(y), wh_3d * 0.56, 5.0, 5.0, wh_3d * 0.60, m_stone_trim)
            add_box(-hx + 4.0, float(y) + 4.5, wh_3d * 0.56, 2.0, 2.2, wh_3d * 0.56, m_dark_metal)
        for x in np.linspace(-hx + 12, hx - 12, 5):
            add_box(float(x), -hy + 2.0, wh_3d * 0.56, 5.0, 5.0, wh_3d * 0.60, m_stone_trim)
        # Art Deco bronze transom grille & stepped setback crown
        add_box(0, 0, wh_3d * 0.89, 2 * hx - 4.0, 2 * hy - 4.0, 6.0, m_dark_metal)
        add_box(0, 0, wh_3d * 0.96, 2 * hx * 0.78, 2 * hy * 0.80, 9.0, m_stone_trim)
        add_box(0, 0, wh_3d * 1.05, 2 * hx * 0.56, 2 * hy * 0.64, 11.0, m_brass)
        add_box(0, 0, wh_3d * 1.13, 2 * hx * 0.34, 2 * hy * 0.42, 7.0, m_warm_lamp if not is_b else m_verdigris)

    elif style == "phoenixStepsBalustrade":
        # OD-3: Carved Beaux-Arts SF civic granite balustrade + wrought-iron rail + 3 amber globe lamps
        plinth_h = max(10.0, wh_3d * 0.22)
        wall_h = wh_3d * 0.68
        add_box(0, 0, plinth_h * 0.5, 2 * hx, 2 * hy, plinth_h, m_basalt)
        add_box(0, 0, plinth_h + wall_h * 0.5, 2 * hx - 3.0, 2 * hy - 3.0, wall_h, m_stone_trim)
        # Recessed architectural stone panels & wrought-iron cresting
        for y in (-hy * 0.32, hy * 0.32):
            add_box(-hx - 0.6, float(y), plinth_h + wall_h * 0.5, 2.6, hy * 0.44, wall_h * 0.62, m_concrete)
            add_box(-hx - 1.6, float(y), plinth_h + wall_h * 0.5, 1.6, hy * 0.34, wall_h * 0.44, m_verdigris)
        add_box(0, 0, plinth_h + wall_h + 3.0, 2 * hx + 4.0, 2 * hy + 4.0, 6.0, m_concrete)
        z_cap = plinth_h + wall_h + 6.0
        # Wrought-iron rail connecting the 3 Beaux-Arts globe lantern pedestals
        add_box(0, 0, z_cap + 6.5, 3.0, 2 * hy - 22.0, 2.6, m_dark_metal)
        for y in (-hy * 0.58, 0.0, hy * 0.58):
            add_box(0, float(y), z_cap + 5.0, 24.0, 24.0, 10.0, m_basalt)
            add_box(0, float(y), z_cap + 11.0, 20.0, 20.0, 3.0, m_brass)
            add_cyl(0, float(y), z_cap + 17.5, 6.5, 9.0, m_warm_lamp, 14)
            add_cyl(0, float(y), z_cap + 23.0, 5.0, 2.5, m_verdigris, 14)
        if is_b:
            add_box(-hx - 1.5, 0.0, plinth_h + wall_h * 0.52, 2.4, 22.0, 14.0, m_brass)


def setup_exact_iso_camera(lw: int, lh: int, anc_y: float) -> None:
    cam_data = bpy.data.cameras.new("IsoCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = float(max(lw, lh))
    cam_data.clip_start = 1.0
    cam_data.clip_end = 10000.0
    cam_obj = bpy.data.objects.new("IsoCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj

    z_look = (0.5 * lh - anc_y * lh) / COS30
    d = 900.0
    dz = d * math.sqrt(2.0) * math.tan(math.radians(30.0))
    cam_obj.location = (-d, -d, z_look + dz)
    direction = mathutils.Vector((0.0, 0.0, z_look)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def apply_d124_env_postpass(raw_path: Path, out_path: Path) -> None:
    subprocess.run(["python3", str(POSTPASS), str(raw_path), str(out_path), "--mode", "solid"], check=True)


def main() -> None:
    ap = json.loads(ARENA_PRES.read_text(encoding="utf-8"))
    ar = json.loads(ARENA_GEO.read_text(encoding="utf-8"))
    ps = {s["id"]: s for s in ar["permanentSolids"]}
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    for s in ap["solids"]:
        aid = s["assetId"]
        p = ps[s["solidId"]]
        hx, hy = float(p["halfSize"]["x"]), float(p["halfSize"]["y"])
        wh_3d = float(s["wallHeightUnits"]) / COS30
        lw, lh = int(s["logicalCanvasUnits"]["width"]), int(s["logicalCanvasUnits"]["height"])
        dw, dh = int(s["deliveryDimensions"]["width"]), int(s["deliveryDimensions"]["height"])
        anc_y = float(s["footprintCenterAnchorNormalized"]["y"])

        reset_scene(dw, dh)
        build_solid(s["styleFamily"], hx, hy, wh_3d, asset_id=aid)
        setup_exact_iso_camera(lw, lh, anc_y)
        raw = OUT_DIR / f"_raw_{aid}.png"
        bpy.context.scene.render.filepath = str(raw)
        bpy.ops.render.render(write_still=True)
        apply_d124_env_postpass(raw, OUT_DIR / f"{aid}@4x.png")
        raw.unlink()
        print(f"Rendered {aid}@4x.png ({dw}x{dh})")


if __name__ == "__main__":
    main()
