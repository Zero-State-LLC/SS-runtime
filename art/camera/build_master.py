#!/usr/bin/env python3
"""Build the canonical high-detail Blender 4.2.5 LTS Municipal Camera master (`art/camera/camera_master.blend`).

PRD #2 (D-130 / BP-004 / D-124):
- Imports textured 49k-vert Meshy 7 SF Municipal Surveillance Mast (`art/camera/sources/meshy_camera_candidate.glb`)
- Normalizes height to 2.70m with octagonal cast-iron pedestal centered at (0, 0, 0) and 3/4 hero turn (-28 deg)
- Applies D-124 matte painterly-inked AO shader (identical to Player pipeline)
- Cleanly separates the sculpted cantilevered Dome Head from the Permanent Mast so DAMAGED tilts the real
  sculpted dome, CRITICAL adds scorch + fine Bezier exposed conduit tendrils, and DESTROYED cleanly shears
  the dome off leaving a charred headless cast-iron bracket.

Usage:
  ~/tools/blender-4.2/blender --background --factory-startup --python-exit-code 1 \
    --python art/camera/build_master.py
"""
from __future__ import annotations

import math
from pathlib import Path
import bmesh
import bpy
import mathutils

ART_DIR = Path(__file__).resolve().parent
GLB_PATH = ART_DIR / "sources" / "meshy_camera_candidate.glb"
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


def apply_painterly_d124_shader(obj: bpy.types.Object, darken: float = 0.94, scorch_blend: float = 0.0) -> None:
    """Convert Meshy PBR material into matte painterly-inked Civic Seam shading (D-124)."""
    for mat in obj.data.materials:
        if not mat or not mat.use_nodes:
            continue
        nt = mat.node_tree
        nodes = nt.nodes
        links = nt.links
        bsdf = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is None:
            continue

        if "Roughness" in bsdf.inputs:
            for link in list(bsdf.inputs["Roughness"].links):
                links.remove(link)
            bsdf.inputs["Roughness"].default_value = 0.92
        if "Metallic" in bsdf.inputs:
            for link in list(bsdf.inputs["Metallic"].links):
                links.remove(link)
            bsdf.inputs["Metallic"].default_value = 0.05
        if "Specular IOR Level" in bsdf.inputs:
            for link in list(bsdf.inputs["Specular IOR Level"].links):
                links.remove(link)
            bsdf.inputs["Specular IOR Level"].default_value = 0.08
        if "Coat Weight" in bsdf.inputs:
            bsdf.inputs["Coat Weight"].default_value = 0.0

        base_input = bsdf.inputs["Base Color"]
        if base_input.links:
            src_socket = base_input.links[0].from_socket
            links.remove(base_input.links[0])

            hsv = nodes.new("ShaderNodeHueSaturation")
            hsv.inputs["Saturation"].default_value = 1.10 if scorch_blend == 0.0 else 0.72
            hsv.inputs["Value"].default_value = darken
            links.new(src_socket, hsv.inputs["Color"])

            ao = nodes.new("ShaderNodeAmbientOcclusion")
            ao.samples = 16
            ao.inputs["Distance"].default_value = 0.24

            ao_ramp = nodes.new("ShaderNodeValToRGB")
            ao_ramp.color_ramp.elements[0].position = 0.14
            ao_ramp.color_ramp.elements[0].color = (0.36, 0.35, 0.34, 1.0)
            ao_ramp.color_ramp.elements[1].position = 0.85
            ao_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
            links.new(ao.outputs["AO"], ao_ramp.inputs["Fac"])

            mul = nodes.new("ShaderNodeMix")
            mul.data_type = "RGBA"
            mul.blend_type = "MULTIPLY"
            mul.inputs["Factor"].default_value = 0.85
            links.new(hsv.outputs["Color"], mul.inputs["A"])
            links.new(ao_ramp.outputs["Color"], mul.inputs["B"])

            if scorch_blend > 0.0:
                scorch = nodes.new("ShaderNodeMix")
                scorch.data_type = "RGBA"
                scorch.inputs["Factor"].default_value = scorch_blend
                links.new(mul.outputs["Result"], scorch.inputs["A"])
                scorch.inputs["B"].default_value = (0.04, 0.042, 0.045, 1.0)
                links.new(scorch.outputs["Result"], base_input)
            else:
                links.new(mul.outputs["Result"], base_input)


def import_and_normalize_camera() -> bpy.types.Object:
    bpy.ops.import_scene.gltf(filepath=str(GLB_PATH))
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    assert meshes, f"No mesh imported from {GLB_PATH}"

    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    cam_mesh = bpy.context.view_layer.objects.active
    cam_mesh.name = "CameraIntact"

    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    for obj in list(bpy.data.objects):
        if obj != cam_mesh and obj.type == "EMPTY":
            bpy.data.objects.remove(obj, do_unlink=True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Normalize total height to 2.58m and center the octagonal pedestal base (bottom 12% of verts) at (0, 0, 0).
    verts_world = [cam_mesh.matrix_world @ v.co for v in cam_mesh.data.vertices]
    min_z = min(v.z for v in verts_world)
    max_z = max(v.z for v in verts_world)
    height = max(max_z - min_z, 1e-4)
    scale = 2.58 / height

    base_z_cut = min_z + 0.12 * height
    base_verts = [v for v in verts_world if v.z <= base_z_cut]
    base_cx = 0.5 * (min(v.x for v in base_verts) + max(v.x for v in base_verts))
    base_cy = 0.5 * (min(v.y for v in base_verts) + max(v.y for v in base_verts))

    cam_mesh.scale = (scale, scale, scale)
    cam_mesh.location = (-base_cx * scale, -base_cy * scale, -min_z * scale)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    apply_painterly_d124_shader(cam_mesh, darken=0.94, scorch_blend=0.0)
    return cam_mesh


def split_mast_and_dome(intact: bpy.types.Object) -> tuple[bpy.types.Object, bpy.types.Object, mathutils.Vector]:
    """Duplicate intact sculpted mesh into PermanentMast + DetachedDomeHead cleanly along the cantilever collar."""
    # Identify cantilevered dome head vertices: upper region protruding toward -Y beyond mast shaft (y < -0.17, z > 1.65).
    def is_dome_vert(co: mathutils.Vector) -> bool:
        return co.z > 1.68 and co.y < -0.165

    def duplicate_filtered(name: str, keep_fn) -> bpy.types.Object:
        dup = intact.copy()
        dup.data = intact.data.copy()
        dup.name = name
        bpy.context.collection.objects.link(dup)
        bm = bmesh.new()
        bm.from_mesh(dup.data)
        to_del = [f for f in bm.faces if not all(keep_fn(v.co) for v in f.verts)]
        bmesh.ops.delete(bm, geom=to_del, context="FACES")
        # Remove loose verts
        loose = [v for v in bm.verts if not v.link_faces]
        if loose:
            bmesh.ops.delete(bm, geom=loose, context="VERTS")
        bm.to_mesh(dup.data)
        bm.free()
        return dup

    mast_only = duplicate_filtered("CameraMastOnly", lambda co: not is_dome_vert(co))
    dome_head = duplicate_filtered("CameraDomeHead", is_dome_vert)

    # Compute exact pivot at top-rear of dome attachment collar so tilting rotates naturally around mount bolt.
    dome_cos = [v.co for v in dome_head.data.vertices]
    pivot = mathutils.Vector((
        0.5 * (min(c.x for c in dome_cos) + max(c.x for c in dome_cos)),
        max(c.y for c in dome_cos),
        max(c.z for c in dome_cos) - 0.12,
    ))

    # Re-origin CameraDomeHead at pivot so Euler rotations hinge cleanly on the bracket!
    for v in dome_head.data.vertices:
        v.co -= pivot
    dome_head.data.update()
    dome_head.location = pivot

    # Create scorched dome material copy for DAMAGED / CRITICAL states.
    if dome_head.data.materials:
        scorch_mat = dome_head.data.materials[0].copy()
        scorch_mat.name = "CameraDomeScorched"
        dome_head.data.materials[0] = scorch_mat
        apply_painterly_d124_shader(dome_head, darken=0.72, scorch_blend=0.35)

    return mast_only, dome_head, pivot


def add_curved_wire(name: str, points: list[tuple[float, float, float]], radius: float, mat: bpy.types.Material, parent: bpy.types.Object) -> bpy.types.Object:
    curve_data = bpy.data.curves.new(name=f"{name}_Curve", type="CURVE")
    curve_data.dimensions = "3D"
    curve_data.bevel_depth = radius
    curve_data.bevel_resolution = 4
    spline = curve_data.splines.new("BEZIER")
    spline.bezier_points.add(len(points) - 1)
    for i, pt in enumerate(points):
        bp = spline.bezier_points[i]
        bp.co = pt
        bp.handle_left_type = "AUTO"
        bp.handle_right_type = "AUTO"
    obj = bpy.data.objects.new(name, curve_data)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    obj.parent = parent
    return obj


def build_detail_accents(rig_root: bpy.types.Object, pivot: mathutils.Vector) -> None:
    """Add crisp LED status slit + charred broken mount cap + fine Bezier exposed conduit tendrils."""
    # Status LED indicator nestled cleanly on front dome bezel
    led_mat = bpy.data.materials.new("CameraStatusLED")
    led_mat.use_nodes = True
    bsdf = led_mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.18, 0.86, 0.88, 1.0)
    bsdf.inputs["Emission Color"].default_value = (0.20, 0.90, 0.92, 1.0)
    bsdf.inputs["Emission Strength"].default_value = 4.2

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(pivot.x, pivot.y - 0.31, pivot.z - 0.08))
    led = bpy.context.active_object
    led.name = "CameraStatusLED"
    led.scale = (0.045, 0.02, 0.065)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    led.data.materials.append(led_mat)
    led.parent = rig_root

    # Charred dark broken socket cap on the sheared arm (shown only in DESTROYED state)
    char_mat = bpy.data.materials.new("CameraCharMetal")
    char_mat.use_nodes = True
    c_bsdf = char_mat.node_tree.nodes["Principled BSDF"]
    c_bsdf.inputs["Base Color"].default_value = (0.045, 0.048, 0.052, 1.0)
    c_bsdf.inputs["Roughness"].default_value = 0.95

    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.095, depth=0.06, location=(pivot.x, pivot.y - 0.02, pivot.z + 0.02))
    cap = bpy.context.active_object
    cap.name = "DeadCharCap"
    cap.data.materials.append(char_mat)
    cap.parent = rig_root

    # Fine curved Bezier exposed copper & charred wires (thin realistic gauge: 0.008m!)
    copper_mat = bpy.data.materials.new("CameraExposedCopper")
    copper_mat.use_nodes = True
    cu_bsdf = copper_mat.node_tree.nodes["Principled BSDF"]
    cu_bsdf.inputs["Base Color"].default_value = (0.62, 0.32, 0.14, 1.0)
    cu_bsdf.inputs["Roughness"].default_value = 0.68
    cu_bsdf.inputs["Metallic"].default_value = 0.40

    px, py, pz = pivot.x, pivot.y, pivot.z
    add_curved_wire(
        "ExposedWire_1",
        [(px + 0.03, py - 0.02, pz), (px + 0.08, py - 0.08, pz - 0.14), (px + 0.05, py - 0.11, pz - 0.30)],
        0.008, copper_mat, rig_root,
    )
    add_curved_wire(
        "ExposedWire_2",
        [(px - 0.03, py - 0.02, pz), (px - 0.09, py - 0.06, pz - 0.12), (px - 0.06, py - 0.10, pz - 0.26)],
        0.007, char_mat, rig_root,
    )
    add_curved_wire(
        "ExposedWire_3",
        [(px, py - 0.04, pz - 0.02), (px + 0.02, py - 0.14, pz - 0.16), (px - 0.02, py - 0.16, pz - 0.34)],
        0.007, copper_mat, rig_root,
    )


def setup_camera_and_lighting() -> None:
    """Elevated 45-deg orthographic camera matching Player scale (131.3 px/m) + overcast SF lighting."""
    scene = bpy.context.scene

    world = bpy.data.worlds.new("CivicSeamWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.50, 0.52, 0.54, 1.0)
    bg.inputs["Strength"].default_value = 0.88

    sun_data = bpy.data.lights.new("CivicKeySun", type="SUN")
    sun_data.energy = 2.6
    sun_data.angle = math.radians(18.0)
    sun_data.color = (1.0, 0.97, 0.92)
    sun_obj = bpy.data.objects.new("CivicKeySun", sun_data)
    bpy.context.collection.objects.link(sun_obj)
    sun_obj.rotation_euler = (math.radians(42.0), math.radians(-15.0), math.radians(-32.0))

    rim_data = bpy.data.lights.new("CivicRimSun", type="SUN")
    rim_data.energy = 0.70
    rim_data.angle = math.radians(24.0)
    rim_data.color = (0.78, 0.86, 0.94)
    rim_obj = bpy.data.objects.new("CivicRimSun", rim_data)
    bpy.context.collection.objects.link(rim_obj)
    rim_obj.rotation_euler = (math.radians(55.0), math.radians(20.0), math.radians(145.0))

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
    intact = import_and_normalize_camera()
    mast_only, dome_head, pivot = split_mast_and_dome(intact)

    # Parent all camera geometry to RigRoot and apply crisp -28 deg 3/4 hero turn so cantilevered arm,
    # riveted ochre utility box, external conduit, and dome visor all read cleanly in 2.5D.
    rig_root = bpy.data.objects.new("CameraRigRoot", None)
    bpy.context.collection.objects.link(rig_root)
    for obj in (intact, mast_only, dome_head):
        obj.parent = rig_root
    build_detail_accents(rig_root, pivot)
    rig_root.location = (0.04, 0.0, 0.14)
    rig_root.rotation_euler = (0.0, 0.0, math.radians(-28.0))

    setup_camera_and_lighting()
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_OUT))
    print(f"Saved high-detail Blender Camera master: {BLEND_OUT} (pivot={tuple(round(x, 3) for x in pivot)})")


if __name__ == "__main__":
    main()
