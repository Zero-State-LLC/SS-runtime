#!/usr/bin/env python3
"""Build the canonical editable Blender 4.2.5 LTS Municipal Camera master (`art/camera/camera_master.blend`).

PRD #2 (D-130 / BP-004 / D-124):
- SF Civic Cast-Iron Mast + Overhead Cantilevered Dome
- 100% procedural hard-surface Blender 4.2.5 LTS geometry (0 Meshy credits)
- Modular intact / damaged / critical / destroy-FX / destroyed-remnant collections
- Shared elevated 45-deg orthographic projection & overcast Civic Seam lighting matching Player (`131.3 px/m`)

Usage:
  ~/tools/blender-4.2/blender --background --factory-startup --python-exit-code 1 \
    --python art/camera/build_master.py
"""
from __future__ import annotations

import math
from pathlib import Path
import bpy
import mathutils

ART_DIR = Path(__file__).resolve().parent
BLEND_OUT = ART_DIR / "camera_master.blend"


def reset_scene() -> None:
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
    scene.cycles.transparent_max_bounces = 6
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 4
    scene.render.film_transparent = True
    scene.render.resolution_x = 256
    scene.render.resolution_y = 384
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.render.image_settings.compression = 100
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    scene.view_settings.gamma = 1.0


def make_painterly_mat(
    name: str,
    base_rgb: tuple[float, float, float],
    roughness: float = 0.90,
    metallic: float = 0.05,
    ao_dark: float = 0.34,
    noise_scale: float = 14.0,
    noise_strength: float = 0.14,
    emit_rgb: tuple[float, float, float] | None = None,
    emit_strength: float = 0.0,
    alpha: float = 1.0,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes = nt.nodes
    links = nt.links
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.12 if roughness > 0.6 else 0.45
    if "Alpha" in bsdf.inputs:
        bsdf.inputs["Alpha"].default_value = alpha
    if emit_rgb is not None and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (*emit_rgb, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit_strength

    # Subtle procedural painterly weathering + Ambient Occlusion crevice multiply (D-124).
    tex_coord = nodes.new("ShaderNodeTexCoord")
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = noise_scale
    noise.inputs["Detail"].default_value = 5.0
    noise.inputs["Roughness"].default_value = 0.65
    links.new(tex_coord.outputs["Object"], noise.inputs["Vector"])

    dark_rgb = tuple(max(0.0, c * (1.0 - noise_strength)) for c in base_rgb)
    light_rgb = tuple(min(1.0, c * (1.0 + noise_strength * 0.6)) for c in base_rgb)
    n_mix = nodes.new("ShaderNodeMix")
    n_mix.data_type = "RGBA"
    n_mix.inputs["A"].default_value = (*dark_rgb, 1.0)
    n_mix.inputs["B"].default_value = (*light_rgb, 1.0)
    links.new(noise.outputs["Fac"], n_mix.inputs["Factor"])

    ao = nodes.new("ShaderNodeAmbientOcclusion")
    ao.samples = 16
    ao.inputs["Distance"].default_value = 0.28

    ao_ramp = nodes.new("ShaderNodeValToRGB")
    ao_ramp.color_ramp.elements[0].position = 0.12
    ao_ramp.color_ramp.elements[0].color = (ao_dark, ao_dark, ao_dark, 1.0)
    ao_ramp.color_ramp.elements[1].position = 0.85
    ao_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    links.new(ao.outputs["AO"], ao_ramp.inputs["Fac"])

    mul = nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs["Factor"].default_value = 0.85
    links.new(n_mix.outputs["Result"], mul.inputs["A"])
    links.new(ao_ramp.outputs["Color"], mul.inputs["B"])
    links.new(mul.outputs["Result"], bsdf.inputs["Base Color"])
    return mat


def get_or_create_collection(name: str) -> bpy.types.Collection:
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col


def link_only(obj: bpy.types.Object, col: bpy.types.Collection) -> bpy.types.Object:
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)
    return obj


def set_mat(obj: bpy.types.Object, mat: bpy.types.Material) -> bpy.types.Object:
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    return obj


def add_cylinder(
    name: str,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    radius: float,
    depth: float,
    loc: tuple[float, float, float],
    rot: tuple[float, float, float] = (0.0, 0.0, 0.0),
    verts: int = 24,
) -> bpy.types.Object:
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    return set_mat(link_only(obj, col), mat)


def add_cone(
    name: str,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    r1: float,
    r2: float,
    depth: float,
    loc: tuple[float, float, float],
    verts: int = 16,
) -> bpy.types.Object:
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    return set_mat(link_only(obj, col), mat)


def add_box(
    name: str,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    size: tuple[float, float, float],
    loc: tuple[float, float, float],
    rot: tuple[float, float, float] = (0.0, 0.0, 0.0),
) -> bpy.types.Object:
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return set_mat(link_only(obj, col), mat)


def add_sphere(
    name: str,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    radius: float,
    loc: tuple[float, float, float],
    scale: tuple[float, float, float] = (1.0, 1.0, 1.0),
    segments: int = 24,
) -> bpy.types.Object:
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=16, radius=radius, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return set_mat(link_only(obj, col), mat)


def build_materials() -> dict[str, bpy.types.Material]:
    return {
        "iron": make_painterly_mat("SF_CastIron", (0.14, 0.16, 0.19), roughness=0.88, metallic=0.18, noise_scale=12.0),
        "iron_dark": make_painterly_mat("SF_IronDark", (0.08, 0.09, 0.11), roughness=0.92, metallic=0.12),
        "box_gray": make_painterly_mat("SF_UtilityBox", (0.30, 0.33, 0.36), roughness=0.88, metallic=0.08),
        "stencil_ochre": make_painterly_mat("SF_StencilOchre", (0.64, 0.49, 0.22), roughness=0.92, metallic=0.0),
        "dome_shell": make_painterly_mat("SF_CivicDomeShell", (0.70, 0.68, 0.63), roughness=0.86, metallic=0.04, noise_scale=10.0),
        "dome_hood": make_painterly_mat("SF_DomeHoodSlate", (0.24, 0.27, 0.30), roughness=0.88, metallic=0.10),
        "optic_glass": make_painterly_mat("SF_SmokedOptic", (0.05, 0.07, 0.09), roughness=0.32, metallic=0.10, ao_dark=0.55),
        "lens_inner": make_painterly_mat("SF_LensBarrel", (0.12, 0.16, 0.19), roughness=0.45, metallic=0.25),
        "led_status": make_painterly_mat(
            "SF_StatusLED", (0.20, 0.72, 0.78), roughness=0.40, metallic=0.0,
            emit_rgb=(0.24, 0.85, 0.90), emit_strength=3.6
        ),
        "scorch": make_painterly_mat("SF_ScorchChar", (0.05, 0.05, 0.055), roughness=0.96, metallic=0.0, noise_scale=18.0),
        "copper": make_painterly_mat("SF_ExposedCopper", (0.58, 0.30, 0.14), roughness=0.72, metallic=0.35),
        "spark": make_painterly_mat(
            "SF_ImpactSpark", (1.0, 0.72, 0.24), roughness=0.30, metallic=0.0,
            emit_rgb=(1.0, 0.68, 0.18), emit_strength=7.5
        ),
        "smoke": make_painterly_mat("SF_SmokePuff", (0.26, 0.28, 0.30), roughness=0.98, metallic=0.0, alpha=0.52),
    }


def build_mast(mats: dict[str, bpy.types.Material]) -> None:
    """Permanent SF Cast-Iron Mast + bolted octagonal base + utility box + cantilevered arm."""
    col = get_or_create_collection("PermanentMast")

    # 1. Bolted octagonal cast-iron pedestal base (Z = 0.00..0.44m)
    add_cylinder("Base_Plinth", col, mats["iron_dark"], radius=0.24, depth=0.14, loc=(0.0, 0.0, 0.07), verts=8)
    add_cone("Base_Taper", col, mats["iron"], r1=0.20, r2=0.13, depth=0.22, loc=(0.0, 0.0, 0.25), verts=8)
    add_cylinder("Base_Collar", col, mats["iron_dark"], radius=0.135, depth=0.07, loc=(0.0, 0.0, 0.39), verts=16)

    # 8 hex anchor bolts around base plinth
    for i in range(8):
        ang = i * math.pi / 4.0 + math.pi / 8.0
        bx = math.cos(ang) * 0.205
        by = math.sin(ang) * 0.205
        add_cylinder(f"Base_Bolt_{i}", col, mats["box_gray"], radius=0.018, depth=0.035, loc=(bx, by, 0.155), verts=6)

    # 2. Fluted municipal steel pole (Z = 0.40..2.38m)
    add_cylinder("Mast_Shaft", col, mats["iron"], radius=0.078, depth=1.98, loc=(0.0, 0.0, 1.39), verts=16)
    for i in range(6):
        ang = i * math.pi / 3.0
        add_cylinder(
            f"Mast_Flute_{i}", col, mats["iron_dark"], radius=0.016, depth=1.84,
            loc=(math.cos(ang) * 0.074, math.sin(ang) * 0.074, 1.36), verts=8
        )
    # Clamp collars along shaft
    for idx, z in enumerate((0.88, 1.38, 2.08, 2.34)):
        add_cylinder(f"Mast_Ring_{idx}", col, mats["iron_dark"], radius=0.098, depth=0.055, loc=(0.0, 0.0, z), verts=16)

    # 3. Mid-mast weatherproof utility junction box (Z = 0.92..1.34m, mounted front-right)
    add_box("UtilityBox_Body", col, mats["box_gray"], (0.20, 0.16, 0.38), (0.09, -0.10, 1.13))
    add_box("UtilityBox_Door", col, mats["iron"], (0.17, 0.025, 0.32), (0.09, -0.185, 1.13))
    add_box("UtilityBox_Stencil", col, mats["stencil_ochre"], (0.14, 0.012, 0.055), (0.09, -0.198, 1.22))
    add_box("UtilityBox_Latch", col, mats["iron_dark"], (0.03, 0.03, 0.06), (0.16, -0.195, 1.11))
    # Rigid conduit pipe from box up to mast head
    add_cylinder("Mast_Conduit", col, mats["iron_dark"], radius=0.018, depth=1.08, loc=(0.10, -0.04, 1.82), verts=10)

    # 4. Cantilevered overhead mounting arm + gusset brace (Z = 2.18..2.66m)
    add_cylinder("Mast_Cap", col, mats["iron_dark"], radius=0.105, depth=0.08, loc=(0.0, 0.0, 2.40), verts=16)
    add_box("Cantilever_Arm", col, mats["iron"], (0.11, 0.34, 0.09), (0.0, -0.14, 2.46))
    add_box(
        "Cantilever_Brace", col, mats["iron_dark"], (0.06, 0.28, 0.055),
        (0.0, -0.11, 2.30), rot=(math.radians(-42.0), 0.0, 0.0)
    )
    add_cylinder("Mount_Flange", col, mats["iron_dark"], radius=0.14, depth=0.06, loc=(0.0, -0.24, 2.52), verts=16)


def build_dome_and_damage_layers(mats: dict[str, bpy.types.Material]) -> None:
    """Create modular dome head + damage/critical/destroy/destroyed layers around head pivot (0, -0.24, 2.54)."""
    pivot = bpy.data.objects.new("DomePivot", None)
    pivot.location = (0.0, -0.24, 2.54)
    bpy.context.scene.collection.objects.link(pivot)

    def parent_to_pivot(obj: bpy.types.Object) -> bpy.types.Object:
        obj.parent = pivot
        obj.matrix_parent_inverse = pivot.matrix_world.inverted()
        return obj

    # A. Operational / Intact Dome Assembly
    col_intact = get_or_create_collection("DomeIntact")
    parent_to_pivot(add_cylinder("Dome_Neck", col_intact, mats["iron_dark"], 0.14, 0.08, (0.0, -0.24, 2.56), verts=20))
    parent_to_pivot(add_cylinder("Dome_Crown", col_intact, mats["dome_shell"], 0.25, 0.20, (0.0, -0.24, 2.68), verts=24))
    parent_to_pivot(add_cone("Dome_TopCap", col_intact, mats["dome_hood"], 0.26, 0.21, 0.07, (0.0, -0.24, 2.81), verts=24))
    # Overhanging sunshield visor at front (-Y)
    parent_to_pivot(
        add_box("Dome_Sunshield", col_intact, mats["dome_hood"], (0.34, 0.16, 0.055), (0.0, -0.42, 2.74), rot=(math.radians(14.0), 0.0, 0.0))
    )
    # Recessed status LED bar on front bezel
    parent_to_pivot(add_box("Dome_StatusLED", col_intact, mats["led_status"], (0.14, 0.035, 0.036), (0.0, -0.475, 2.67)))
    # Smoked glass optic hemisphere under the crown
    parent_to_pivot(add_sphere("Dome_Optic", col_intact, mats["optic_glass"], 0.19, (0.0, -0.24, 2.52), scale=(1.0, 1.0, 0.82)))
    # Internal sweeping optical lens aperture (visible through front-bottom edge)
    lens = add_cylinder(
        "Dome_LensEye", col_intact, mats["lens_inner"], 0.068, 0.09, (0.0, -0.39, 2.47),
        rot=(math.radians(70.0), 0.0, 0.0), verts=16
    )
    parent_to_pivot(lens)
    lens_glint = add_cylinder(
        "Dome_LensGlint", col_intact, mats["led_status"], 0.034, 0.02, (0.0, -0.432, 2.455),
        rot=(math.radians(70.0), 0.0, 0.0), verts=14
    )
    parent_to_pivot(lens_glint)

    # B. Damaged Overlay (DAMAGED = 2: scorch mark + cracked panel wedge)
    col_dmg = get_or_create_collection("DamageOverlay")
    parent_to_pivot(add_box("Dmg_Scorch_1", col_dmg, mats["scorch"], (0.18, 0.08, 0.16), (-0.15, -0.38, 2.68), rot=(0.1, 0.2, 0.4)))
    parent_to_pivot(add_box("Dmg_Crack_1", col_dmg, mats["iron_dark"], (0.04, 0.14, 0.18), (0.14, -0.40, 2.66), rot=(0.15, -0.35, -0.2)))

    # C. Critical Overlay (CRITICAL = 1: sheared side panel, exposed copper conduit loops, amber warning, smoke curl)
    col_crit = get_or_create_collection("CriticalOverlay")
    parent_to_pivot(add_box("Crit_Gash", col_crit, mats["scorch"], (0.24, 0.14, 0.22), (0.15, -0.36, 2.68), rot=(0.1, 0.25, -0.35)))
    parent_to_pivot(add_cylinder("Crit_Wire_1", col_crit, mats["copper"], 0.016, 0.26, (0.24, -0.34, 2.48), rot=(0.25, 0.55, 0.2), verts=8))
    parent_to_pivot(add_cylinder("Crit_Wire_2", col_crit, mats["iron_dark"], 0.015, 0.28, (0.19, -0.38, 2.44), rot=(-0.2, 0.35, 0.4), verts=8))
    parent_to_pivot(add_cylinder("Crit_Wire_3", col_crit, mats["copper"], 0.014, 0.22, (-0.22, -0.34, 2.50), rot=(0.3, -0.5, 0.1), verts=8))
    parent_to_pivot(add_sphere("Crit_SparkCore", col_crit, mats["spark"], 0.055, (0.22, -0.38, 2.62)))
    add_sphere("Crit_Smoke_1", col_crit, mats["smoke"], 0.11, (0.14, -0.26, 2.94), scale=(1.1, 1.0, 0.85), segments=14)
    add_sphere("Crit_Smoke_2", col_crit, mats["smoke"], 0.14, (0.22, -0.22, 3.10), scale=(1.2, 1.0, 0.82), segments=14)

    # D. Destroy Burst FX (camera_destroy_01..04: flash core, flying shards, smoke plume)
    col_fx = get_or_create_collection("DestroyFX")
    add_sphere("FX_FlashCore", col_fx, mats["spark"], 0.24, (0.0, -0.26, 2.66), scale=(1.15, 1.0, 1.0), segments=16)
    shard_specs = [
        ("FX_Shard_1", mats["dome_shell"], (0.13, 0.06, 0.10), (-0.34, -0.30, 2.86), (0.4, 0.7, 0.3)),
        ("FX_Shard_2", mats["dome_hood"], (0.15, 0.05, 0.09), (0.36, -0.26, 2.82), (-0.5, 0.4, 0.8)),
        ("FX_Shard_3", mats["optic_glass"], (0.10, 0.05, 0.10), (-0.26, -0.44, 2.46), (0.8, -0.4, 0.2)),
        ("FX_Shard_4", mats["dome_shell"], (0.11, 0.05, 0.08), (0.30, -0.40, 2.42), (-0.3, -0.8, 0.5)),
        ("FX_Shard_5", mats["spark"], (0.07, 0.07, 0.07), (0.04, -0.42, 2.92), (0.5, 0.5, 0.5)),
    ]
    for name, mat, sz, loc, rot in shard_specs:
        add_box(name, col_fx, mat, sz, loc, rot)
    add_sphere("FX_Smoke_A", col_fx, mats["smoke"], 0.20, (-0.10, -0.24, 2.86), scale=(1.2, 1.0, 0.9), segments=14)
    add_sphere("FX_Smoke_B", col_fx, mats["smoke"], 0.24, (0.14, -0.22, 3.04), scale=(1.25, 1.0, 0.85), segments=14)
    add_sphere("FX_Smoke_C", col_fx, mats["smoke"], 0.18, (0.02, -0.26, 3.22), scale=(1.15, 1.0, 0.8), segments=14)

    # E. Destroyed Remnant (DESTROYED = 0: charred sheared-open empty crown stub + dangling bent wires + faint wisp)
    col_dead = get_or_create_collection("DestroyedRemnant")
    add_cylinder("Dead_CharNeck", col_dead, mats["scorch"], 0.14, 0.09, (0.0, -0.24, 2.56), verts=16)
    # Jagged broken collar rim (hollowed open dark center)
    add_cylinder("Dead_EmptySocket", col_dead, mats["scorch"], 0.17, 0.07, (0.0, -0.24, 2.62), rot=(0.14, -0.18, 0.0), verts=12)
    add_box("Dead_BrokenRim_L", col_dead, mats["dome_hood"], (0.10, 0.12, 0.11), (-0.13, -0.22, 2.66), rot=(0.2, 0.35, 0.2))
    add_box("Dead_BrokenRim_R", col_dead, mats["scorch"], (0.09, 0.10, 0.08), (0.13, -0.26, 2.63), rot=(-0.25, -0.4, 0.1))
    add_cylinder("Dead_Wire_1", col_dead, mats["copper"], 0.015, 0.32, (0.08, -0.34, 2.42), rot=(0.35, 0.25, 0.1), verts=8)
    add_cylinder("Dead_Wire_2", col_dead, mats["iron_dark"], 0.015, 0.36, (-0.06, -0.35, 2.38), rot=(0.28, -0.32, 0.2), verts=8)
    add_sphere("Dead_Wisp_1", col_dead, mats["smoke"], 0.085, (0.04, -0.24, 2.84), scale=(1.1, 1.0, 0.8), segments=12)
    add_sphere("Dead_Wisp_2", col_dead, mats["smoke"], 0.105, (0.10, -0.22, 2.98), scale=(1.2, 1.0, 0.75), segments=12)


def setup_camera_and_lighting() -> None:
    """Elevated 45-deg orthographic camera (exact 131.3 px/m Player scale) + overcast SF Civic Seam lighting."""
    scene = bpy.context.scene

    world = bpy.data.worlds.new("CivicSeamWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.50, 0.52, 0.54, 1.0)
    bg.inputs["Strength"].default_value = 0.85

    sun_data = bpy.data.lights.new("CivicKeySun", type="SUN")
    sun_data.energy = 2.6
    sun_data.angle = math.radians(18.0)
    sun_data.color = (1.0, 0.97, 0.92)
    sun_obj = bpy.data.objects.new("CivicKeySun", sun_data)
    bpy.context.collection.objects.link(sun_obj)
    sun_obj.rotation_euler = (math.radians(42.0), math.radians(-15.0), math.radians(-32.0))

    rim_data = bpy.data.lights.new("CivicRimSun", type="SUN")
    rim_data.energy = 0.65
    rim_data.angle = math.radians(24.0)
    rim_data.color = (0.78, 0.86, 0.94)
    rim_obj = bpy.data.objects.new("CivicRimSun", rim_data)
    bpy.context.collection.objects.link(rim_obj)
    rim_obj.rotation_euler = (math.radians(55.0), math.radians(20.0), math.radians(145.0))

    # 256x384 @4x matching Player's 131.3 px/m: ortho_scale = 2.925m -> anchor (128, 352) places Z=0 at y=352.
    cam_data = bpy.data.cameras.new("SpriteCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.925
    cam_obj = bpy.data.objects.new("SpriteCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    z_look = ((0.5 - 32.0 / 384.0) * cam_data.ortho_scale) / math.cos(math.radians(45.0))
    dist = 8.0
    cam_obj.location = (0.0, -dist, z_look + dist)
    direction = mathutils.Vector((0.0, 0.0, z_look)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def main() -> None:
    reset_scene()
    mats = build_materials()
    build_mast(mats)
    build_dome_and_damage_layers(mats)
    setup_camera_and_lighting()

    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_OUT))
    print(f"Saved Blender Camera master: {BLEND_OUT}")


if __name__ == "__main__":
    main()
