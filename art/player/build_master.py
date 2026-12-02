#!/usr/bin/env python3
"""Build the canonical editable Blender 4.2 LTS Player master (`art/player/player_master.blend`).

PRD: SS-specs intent/2026-11-29-player-source-pipeline.md (D-129 / BP-002 / D-124).
Usage:
  ~/tools/blender-4.2/blender --background --factory-startup --python-exit-code 1 \
    --python art/player/build_master.py
"""
from __future__ import annotations

import math
from pathlib import Path
import bpy
import mathutils

ART_DIR = Path(__file__).resolve().parent
GLB_PATH = ART_DIR / "sources" / "meshy_player_candidate.glb"
BLEND_OUT = ART_DIR / "player_master.blend"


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
    scene.cycles.transparent_max_bounces = 4
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 4
    scene.render.film_transparent = True
    scene.render.resolution_x = 256
    scene.render.resolution_y = 256
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.render.image_settings.compression = 100
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    scene.view_settings.gamma = 1.0


def import_and_normalize_mesh() -> bpy.types.Object:
    bpy.ops.import_scene.gltf(filepath=str(GLB_PATH))
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    assert meshes, f"No mesh imported from {GLB_PATH}"

    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    body = bpy.context.view_layer.objects.active
    body.name = "PlayerBody"

    # Remove empty parent transforms from glTF hierarchy while preserving world transform.
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    for obj in list(bpy.data.objects):
        if obj != body and obj.type == "EMPTY":
            bpy.data.objects.remove(obj, do_unlink=True)

    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Normalize height to 1.80 m, feet at Z=0, centered in X/Y.
    bb = [body.matrix_world @ mathutils.Vector(c) for c in body.bound_box]
    min_x = min(v.x for v in bb)
    max_x = max(v.x for v in bb)
    min_y = min(v.y for v in bb)
    max_y = max(v.y for v in bb)
    min_z = min(v.z for v in bb)
    max_z = max(v.z for v in bb)
    height = max(max_z - min_z, 1e-4)
    scale = 1.80 / height
    body.scale = (scale, scale, scale)
    body.location = (
        -((min_x + max_x) * 0.5) * scale,
        -((min_y + max_y) * 0.5) * scale,
        -min_z * scale,
    )
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return body


def apply_painterly_d124_shader(body: bpy.types.Object) -> None:
    """Convert Meshy PBR material into matte painterly-inked Civic Seam shading (D-124)."""
    for mat in body.data.materials:
        if not mat or not mat.use_nodes:
            continue
        nt = mat.node_tree
        nodes = nt.nodes
        links = nt.links

        bsdf = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is None:
            continue

        # Kill glossy/plastic reflections completely.
        if "Roughness" in bsdf.inputs:
            for link in list(bsdf.inputs["Roughness"].links):
                links.remove(link)
            bsdf.inputs["Roughness"].default_value = 0.95
        if "Metallic" in bsdf.inputs:
            for link in list(bsdf.inputs["Metallic"].links):
                links.remove(link)
            bsdf.inputs["Metallic"].default_value = 0.0
        if "Specular IOR Level" in bsdf.inputs:
            for link in list(bsdf.inputs["Specular IOR Level"].links):
                links.remove(link)
            bsdf.inputs["Specular IOR Level"].default_value = 0.05
        if "Coat Weight" in bsdf.inputs:
            bsdf.inputs["Coat Weight"].default_value = 0.0

        # Multiply baked base color by Ambient Occlusion for crisp painted fold depth.
        base_input = bsdf.inputs["Base Color"]
        if base_input.links:
            src_socket = base_input.links[0].from_socket
            links.remove(base_input.links[0])

            # Slight saturation & contrast lift to preserve ochre accents without plastic sheen.
            hsv = nodes.new("ShaderNodeHueSaturation")
            hsv.inputs["Saturation"].default_value = 1.12
            hsv.inputs["Value"].default_value = 0.94
            links.new(src_socket, hsv.inputs["Color"])

            ao = nodes.new("ShaderNodeAmbientOcclusion")
            ao.samples = 16
            ao.inputs["Distance"].default_value = 0.22

            ao_ramp = nodes.new("ShaderNodeValToRGB")
            ao_ramp.color_ramp.elements[0].position = 0.15
            ao_ramp.color_ramp.elements[0].color = (0.38, 0.36, 0.35, 1.0)
            ao_ramp.color_ramp.elements[1].position = 0.85
            ao_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
            links.new(ao.outputs["AO"], ao_ramp.inputs["Fac"])

            mix = nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 0.85
            links.new(hsv.outputs["Color"], mix.inputs["A"])
            links.new(ao_ramp.outputs["Color"], mix.inputs["B"])
            links.new(mix.outputs["Result"], base_input)


def create_armature_and_bind(body: bpy.types.Object) -> bpy.types.Object:
    """Create named 15-bone humanoid rig in Player's A-pose and bind with automatic weights."""
    arm_data = bpy.data.armatures.new("PlayerRigData")
    arm_obj = bpy.data.objects.new("PlayerRig", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_bone(name: str, head: tuple[float, float, float], tail: tuple[float, float, float], parent: str | None = None, connected: bool = False):
        b = eb.new(name)
        b.head = head
        b.tail = tail
        if parent:
            b.parent = eb[parent]
            b.use_connect = connected
        return b

    # Core spine (front is -Y, right of character is -X, left of character is +X)
    add_bone("root", (0.0, 0.0, 0.0), (0.0, 0.0, 0.20))
    add_bone("pelvis", (0.0, 0.0, 0.92), (0.0, 0.0, 1.08), "root")
    add_bone("spine", (0.0, 0.0, 1.08), (0.0, 0.0, 1.38), "pelvis", True)
    add_bone("chest", (0.0, 0.0, 1.38), (0.0, 0.0, 1.52), "spine", True)
    add_bone("head", (0.0, 0.0, 1.52), (0.0, 0.0, 1.78), "chest", True)

    # Arms (A-pose matching Meshy mesh: shoulders at +-0.18, elbows +-0.32, wrists +-0.46)
    add_bone("upper_arm_R", (-0.17, 0.01, 1.41), (-0.31, 0.01, 1.18), "chest")
    add_bone("forearm_R", (-0.31, 0.01, 1.18), (-0.45, -0.02, 0.95), "upper_arm_R", True)
    add_bone("upper_arm_L", (0.17, 0.01, 1.41), (0.31, 0.01, 1.18), "chest")
    add_bone("forearm_L", (0.31, 0.01, 1.18), (0.45, -0.02, 0.95), "upper_arm_L", True)

    # Legs (hips +-0.11, knees +-0.13, ankles +-0.14)
    add_bone("thigh_R", (-0.11, 0.0, 0.90), (-0.13, -0.01, 0.48), "pelvis")
    add_bone("shin_R", (-0.13, -0.01, 0.48), (-0.14, 0.02, 0.11), "thigh_R", True)
    add_bone("foot_R", (-0.14, 0.02, 0.11), (-0.14, -0.14, 0.03), "shin_R", True)

    add_bone("thigh_L", (0.11, 0.0, 0.90), (0.13, -0.01, 0.48), "pelvis")
    add_bone("shin_L", (0.13, -0.01, 0.48), (0.14, 0.02, 0.11), "thigh_L", True)
    add_bone("foot_L", (0.14, 0.02, 0.11), (0.14, -0.14, 0.03), "shin_L", True)

    bpy.ops.object.mode_set(mode="OBJECT")

    # Deterministic smooth capsule-distance skinning (works cleanly on multi-part Meshy meshes
    # where Blender's Bone Heat solver fails on non-manifold pouches/straps).
    arm_mod = body.modifiers.new(name="Armature", type="ARMATURE")
    arm_mod.object = arm_obj
    body.parent = arm_obj

    bone_segments: list[tuple[str, mathutils.Vector, mathutils.Vector]] = []
    for bone in arm_obj.data.bones:
        if bone.name == "root":
            continue
        body.vertex_groups.new(name=bone.name)
        bone_segments.append((bone.name, bone.head_local.copy(), bone.tail_local.copy()))

    def point_seg_dist(p: mathutils.Vector, a: mathutils.Vector, b: mathutils.Vector) -> float:
        ab = b - a
        denom = ab.length_squared
        if denom < 1e-8:
            return (p - a).length
        t = max(0.0, min(1.0, (p - a).dot(ab) / denom))
        return (p - (a + ab * t)).length

    mesh = body.data
    for v in mesh.vertices:
        p = v.co
        # Restrict arm bones to vertices outside torso cylinder (|x| > 0.165 and z > 0.85)
        # so arm lowering never pulls coat flanks or satchel inward.
        scored: list[tuple[float, str]] = []
        for bname, a, b in bone_segments:
            is_arm = "arm" in bname
            if is_arm:
                if abs(p.x) < 0.175 or p.z < 0.62:
                    continue
                if bname.endswith("_R") and p.x > 0.0:
                    continue
                if bname.endswith("_L") and p.x < 0.0:
                    continue
            if ("thigh" in bname or "shin" in bname or "foot" in bname):
                if bname.endswith("_R") and p.x > 0.04:
                    continue
                if bname.endswith("_L") and p.x < -0.04:
                    continue
            d = point_seg_dist(p, a, b)
            scored.append((d, bname))
        scored.sort(key=lambda item: item[0])
        top = scored[:3]
        raw_w = [(1.0 / ((d + 0.025) ** 3), bname) for d, bname in top]
        total = sum(w for w, _ in raw_w)
        for w, bname in raw_w:
            if w / total >= 0.01:
                body.vertex_groups[bname].add([v.index], w / total, "REPLACE")

    return arm_obj


def attach_civic_pulse_emitter(arm_obj: bpy.types.Object) -> None:
    """Model compact dark-metal Civic Pulse bracer + warm amber indicator snug on forearm_R."""
    # Forearm_R runs (-0.31, 0.01, 1.18) -> (-0.45, -0.02, 0.95); seat compact bracer on front-outer cuff.
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.382, -0.042, 1.028))
    housing = bpy.context.active_object
    housing.name = "CivicPulseHousing"
    housing.scale = (0.044, 0.044, 0.064)
    housing.rotation_euler = (0.0, math.radians(-30.0), 0.0)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    housing_mat = bpy.data.materials.new("CivicPulseMetal")
    housing_mat.use_nodes = True
    bsdf = housing_mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.10, 0.12, 0.14, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.78
    bsdf.inputs["Metallic"].default_value = 0.25
    housing.data.materials.append(housing_mat)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.388, -0.062, 1.025))
    glow = bpy.context.active_object
    glow.name = "CivicPulseIndicator"
    glow.scale = (0.016, 0.012, 0.038)
    glow.rotation_euler = (0.0, math.radians(-30.0), 0.0)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    glow_mat = bpy.data.materials.new("CivicPulseAmber")
    glow_mat.use_nodes = True
    g_bsdf = glow_mat.node_tree.nodes["Principled BSDF"]
    g_bsdf.inputs["Base Color"].default_value = (0.85, 0.62, 0.22, 1.0)
    g_bsdf.inputs["Emission Color"].default_value = (0.96, 0.72, 0.26, 1.0)
    g_bsdf.inputs["Emission Strength"].default_value = 1.4
    glow.data.materials.append(glow_mat)

    # Bind via 100% weight to forearm_R through Armature modifier so it follows bone transforms identically to mesh.
    for part in (housing, glow):
        mod = part.modifiers.new(name="Armature", type="ARMATURE")
        mod.object = arm_obj
        part.parent = arm_obj
        vg = part.vertex_groups.new(name="forearm_R")
        vg.add([v.index for v in part.data.vertices], 1.0, "REPLACE")


def pose_relaxed_idle(arm_obj: bpy.types.Object) -> None:
    """Relax A-pose arms into natural grounded urban stance matching street-corner concept."""
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    pb = arm_obj.pose.bones
    # Lower arms closer to coat flanks with subtle forward elbow bend (clean silhouette, zero clipping).
    pb["upper_arm_R"].rotation_mode = "XYZ"
    pb["upper_arm_R"].rotation_euler = (math.radians(6), math.radians(-8), math.radians(-16))
    pb["forearm_R"].rotation_mode = "XYZ"
    pb["forearm_R"].rotation_euler = (math.radians(12), 0.0, math.radians(4))

    pb["upper_arm_L"].rotation_mode = "XYZ"
    pb["upper_arm_L"].rotation_euler = (math.radians(6), math.radians(8), math.radians(16))
    pb["forearm_L"].rotation_mode = "XYZ"
    pb["forearm_L"].rotation_euler = (math.radians(12), 0.0, math.radians(-4))
    bpy.ops.object.mode_set(mode="OBJECT")


def setup_camera_and_lighting() -> None:
    """Elevated 45-deg orthographic camera (midpoint projection) + overcast SF civic lighting."""
    scene = bpy.context.scene

    # World overcast cool-neutral SF ambient light (matches approved concept L=85, C=11).
    world = bpy.data.worlds.new("CivicSeamWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.50, 0.52, 0.54, 1.0)
    bg.inputs["Strength"].default_value = 0.85

    # Soft directional overcast sun from upper-left (casts shadow down-right like approved concept).
    sun_data = bpy.data.lights.new("CivicKeySun", type="SUN")
    sun_data.energy = 2.6
    sun_data.angle = math.radians(18.0)
    sun_data.color = (1.0, 0.97, 0.92)
    sun_obj = bpy.data.objects.new("CivicKeySun", sun_data)
    bpy.context.collection.objects.link(sun_obj)
    sun_obj.rotation_euler = (math.radians(42.0), math.radians(-15.0), math.radians(-32.0))

    # Subtle cool rim from back-right so dark charcoal coat silhouette separates cleanly.
    rim_data = bpy.data.lights.new("CivicRimSun", type="SUN")
    rim_data.energy = 0.65
    rim_data.angle = math.radians(24.0)
    rim_data.color = (0.78, 0.86, 0.94)
    rim_obj = bpy.data.objects.new("CivicRimSun", rim_data)
    bpy.context.collection.objects.link(rim_obj)
    rim_obj.rotation_euler = (math.radians(55.0), math.radians(20.0), math.radians(145.0))

    # Orthographic camera pitched 45 deg down:
    # ortho_scale=1.95 -> Z_look = 0.375 * 1.95 / cos(45 deg) = 1.034 m places Z=0 feet at pixel y=224.
    cam_data = bpy.data.cameras.new("SpriteCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 1.95
    cam_obj = bpy.data.objects.new("SpriteCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    z_look = (0.375 * cam_data.ortho_scale) / math.cos(math.radians(45.0))
    dist = 8.0
    cam_obj.location = (0.0, -dist, z_look + dist)
    direction = mathutils.Vector((0.0, 0.0, z_look)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def main() -> None:
    reset_scene()
    body = import_and_normalize_mesh()
    apply_painterly_d124_shader(body)
    arm_obj = create_armature_and_bind(body)
    attach_civic_pulse_emitter(arm_obj)
    pose_relaxed_idle(arm_obj)
    setup_camera_and_lighting()

    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_OUT))
    print(f"Saved Blender master: {BLEND_OUT}")


if __name__ == "__main__":
    main()
