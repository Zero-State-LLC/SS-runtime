#!/usr/bin/env python3
"""Build canonical editable Blender 4.2.5 LTS masters for the 5 Standard Enemy families (D-131).

Usage:
  ~/tools/blender-4.2/blender --background --factory-startup --python-exit-code 1 \
    --python art/enemies/build_enemy_master.py -- --actor autonomousInformant
"""
from __future__ import annotations

import argparse
import math
import sys
from pathlib import Path
import bpy
import mathutils

ENEMIES_DIR = Path(__file__).resolve().parent

ACTOR_CONFIGS: dict[str, dict] = {
    "autonomousInformant": {"rig": "biped_mech", "height": 1.56, "z_lift": 0.0, "ortho": 2.08, "leg_z": 0.72, "hip_x": 0.16},
    "cableCarCorrelator": {"rig": "biped_mech", "height": 1.54, "z_lift": 0.08, "ortho": 2.42, "leg_z": 0.60, "hip_x": 0.24},
    "fogAnalyticsCloud": {"rig": "hover_rig", "height": 1.52, "z_lift": 0.18, "ortho": 2.05},
    "sutroSignalWitch": {"rig": "humanoid", "height": 1.84, "z_lift": 0.0, "ortho": 2.15, "arm_x": 0.16, "relaxed": False},
    "victorianVendor": {"rig": "humanoid", "height": 1.70, "z_lift": 0.04, "ortho": 2.16, "arm_x": 0.22, "relaxed": True},
}


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--actor", choices=list(ACTOR_CONFIGS.keys()), required=True)
    return p.parse_args(argv)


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


def apply_painterly_d124_shader(body: bpy.types.Object) -> None:
    for mat in body.data.materials:
        if not mat or not mat.use_nodes:
            continue
        nt = mat.node_tree
        nodes = nt.nodes
        links = nt.links
        bsdf = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is None:
            continue
        for pname, val in (("Roughness", 0.94), ("Metallic", 0.02), ("Specular IOR Level", 0.06), ("Coat Weight", 0.0)):
            if pname in bsdf.inputs:
                for link in list(bsdf.inputs[pname].links):
                    links.remove(link)
                bsdf.inputs[pname].default_value = val

        base_input = bsdf.inputs["Base Color"]
        if base_input.links:
            src_socket = base_input.links[0].from_socket
            links.remove(base_input.links[0])

            hsv = nodes.new("ShaderNodeHueSaturation")
            hsv.inputs["Saturation"].default_value = 1.12
            hsv.inputs["Value"].default_value = 0.94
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

            mix = nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 0.85
            links.new(hsv.outputs["Color"], mix.inputs["A"])
            links.new(ao_ramp.outputs["Color"], mix.inputs["B"])
            links.new(mix.outputs["Result"], base_input)


def import_and_normalize(actor: str, cfg: dict) -> bpy.types.Object:
    glb = ENEMIES_DIR / actor / "sources" / f"meshy_{actor}.glb"
    bpy.ops.import_scene.gltf(filepath=str(glb))
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    assert meshes, f"No mesh in {glb}"
    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    body = bpy.context.view_layer.objects.active
    body.name = "EnemyBody"
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    for obj in list(bpy.data.objects):
        if obj != body and obj.type == "EMPTY":
            bpy.data.objects.remove(obj, do_unlink=True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    bb = [body.matrix_world @ mathutils.Vector(c) for c in body.bound_box]
    min_x, max_x = min(v.x for v in bb), max(v.x for v in bb)
    min_y, max_y = min(v.y for v in bb), max(v.y for v in bb)
    min_z, max_z = min(v.z for v in bb), max(v.z for v in bb)
    scale = cfg["height"] / max(max_z - min_z, 1e-4)
    body.scale = (scale, scale, scale)
    body.location = (
        -0.5 * (min_x + max_x) * scale,
        -0.5 * (min_y + max_y) * scale,
        -min_z * scale + cfg["z_lift"],
    )
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    apply_painterly_d124_shader(body)
    return body


def point_seg_dist(p: mathutils.Vector, a: mathutils.Vector, b: mathutils.Vector) -> float:
    ab = b - a
    denom = ab.length_squared
    if denom < 1e-8:
        return (p - a).length
    t = max(0.0, min(1.0, (p - a).dot(ab) / denom))
    return (p - (a + ab * t)).length


def build_and_bind_rig(body: bpy.types.Object, cfg: dict) -> bpy.types.Object:
    arm_data = bpy.data.armatures.new("EnemyRigData")
    arm_obj = bpy.data.objects.new("EnemyRig", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_bone(name: str, head, tail, parent=None, connected=False):
        b = eb.new(name)
        b.head = head
        b.tail = tail
        if parent:
            b.parent = eb[parent]
            b.use_connect = connected
        return b

    rig_type = cfg["rig"]
    h = cfg["height"]
    add_bone("root", (0.0, 0.0, 0.0), (0.0, 0.0, 0.20))

    if rig_type == "biped_mech":
        lz = cfg["leg_z"]
        hx = cfg["hip_x"]
        add_bone("chassis", (0.0, 0.0, lz), (0.0, 0.0, h * 0.92), "root")
        add_bone("thigh_R", (-hx, 0.0, lz), (-hx, -0.02, lz * 0.50), "chassis")
        add_bone("shin_R", (-hx, -0.02, lz * 0.50), (-hx, 0.02, 0.08), "thigh_R", True)
        add_bone("thigh_L", (hx, 0.0, lz), (hx, -0.02, lz * 0.50), "chassis")
        add_bone("shin_L", (hx, -0.02, lz * 0.50), (hx, 0.02, 0.08), "thigh_L", True)
    elif rig_type == "hover_rig":
        zl = cfg["z_lift"]
        add_bone("core", (0.0, 0.0, zl + h * 0.48), (0.0, 0.0, zl + h * 0.80), "root")
        add_bone("anemometer", (0.0, 0.0, zl + h * 0.80), (0.0, 0.0, zl + h), "core", True)
        add_bone("plumb_bob", (0.0, 0.0, zl + h * 0.45), (0.0, 0.0, zl + 0.04), "core")
    else:  # humanoid
        s = h / 1.80
        add_bone("pelvis", (0.0, 0.0, 0.90 * s), (0.0, 0.0, 1.06 * s), "root")
        add_bone("spine", (0.0, 0.0, 1.06 * s), (0.0, 0.0, 1.36 * s), "pelvis", True)
        add_bone("chest", (0.0, 0.0, 1.36 * s), (0.0, 0.0, 1.50 * s), "spine", True)
        add_bone("head", (0.0, 0.0, 1.50 * s), (0.0, 0.0, 1.76 * s), "chest", True)
        ax = cfg["arm_x"]
        add_bone("upper_arm_R", (-ax, 0.0, 1.38 * s), (-ax - 0.14, 0.0, 1.15 * s), "chest")
        add_bone("forearm_R", (-ax - 0.14, 0.0, 1.15 * s), (-ax - 0.28, -0.02, 0.92 * s), "upper_arm_R", True)
        add_bone("upper_arm_L", (ax, 0.0, 1.38 * s), (ax + 0.14, 0.0, 1.15 * s), "chest")
        add_bone("forearm_L", (ax + 0.14, 0.0, 1.15 * s), (ax + 0.28, -0.02, 0.92 * s), "upper_arm_L", True)
        add_bone("thigh_R", (-0.11 * s, 0.0, 0.88 * s), (-0.12 * s, -0.01, 0.46 * s), "pelvis")
        add_bone("shin_R", (-0.12 * s, -0.01, 0.46 * s), (-0.13 * s, 0.02, 0.08 * s), "thigh_R", True)
        add_bone("thigh_L", (0.11 * s, 0.0, 0.88 * s), (0.12 * s, -0.01, 0.46 * s), "pelvis")
        add_bone("shin_L", (0.12 * s, -0.01, 0.46 * s), (0.13 * s, 0.02, 0.08 * s), "thigh_L", True)

    bpy.ops.object.mode_set(mode="OBJECT")
    arm_mod = body.modifiers.new(name="Armature", type="ARMATURE")
    arm_mod.object = arm_obj
    body.parent = arm_obj

    bone_segments = []
    for bone in arm_obj.data.bones:
        if bone.name == "root":
            continue
        body.vertex_groups.new(name=bone.name)
        bone_segments.append((bone.name, bone.head_local.copy(), bone.tail_local.copy()))

    for v in body.data.vertices:
        p = v.co
        scored = []
        for bname, a, b in bone_segments:
            if rig_type == "biped_mech":
                if ("thigh" in bname or "shin" in bname) and p.z > cfg["leg_z"] + 0.06:
                    continue
                if bname == "chassis" and p.z < cfg["leg_z"] - 0.06:
                    continue
            if "arm" in bname:
                if abs(p.x) < cfg["arm_x"] + 0.02 or p.z < 0.62:
                    continue
                if bname.endswith("_R") and p.x > 0.0:
                    continue
                if bname.endswith("_L") and p.x < 0.0:
                    continue
            if "thigh" in bname or "shin" in bname:
                if bname.endswith("_R") and p.x > 0.03:
                    continue
                if bname.endswith("_L") and p.x < -0.03:
                    continue
            scored.append((point_seg_dist(p, a, b), bname))
        if not scored:
            scored = [(point_seg_dist(p, a, b), bname) for bname, a, b in bone_segments]
        scored.sort(key=lambda item: item[0])
        top = scored[:3]
        raw_w = [(1.0 / ((d + 0.025) ** 3), bname) for d, bname in top]
        total = sum(w for w, _ in raw_w)
        for w, bname in raw_w:
            if w / total >= 0.01:
                body.vertex_groups[bname].add([v.index], w / total, "REPLACE")

    if rig_type == "humanoid" and cfg.get("relaxed"):
        bpy.context.view_layer.objects.active = arm_obj
        bpy.ops.object.mode_set(mode="POSE")
        pb = arm_obj.pose.bones
        pb["upper_arm_R"].rotation_mode = "XYZ"
        pb["upper_arm_R"].rotation_euler = (math.radians(5), math.radians(-6), math.radians(-14))
        pb["upper_arm_L"].rotation_mode = "XYZ"
        pb["upper_arm_L"].rotation_euler = (math.radians(5), math.radians(6), math.radians(14))
        bpy.ops.object.mode_set(mode="OBJECT")

    return arm_obj


def setup_camera_and_lighting(ortho_scale: float) -> None:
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

    cam_data = bpy.data.cameras.new("SpriteCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_scale
    cam_obj = bpy.data.objects.new("SpriteCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    z_look = (0.375 * ortho_scale) / math.cos(math.radians(45.0))
    dist = 8.0
    cam_obj.location = (0.0, -dist, z_look + dist)
    direction = mathutils.Vector((0.0, 0.0, z_look)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def main() -> None:
    args = parse_args()
    cfg = ACTOR_CONFIGS[args.actor]
    reset_scene()
    body = import_and_normalize(args.actor, cfg)
    build_and_bind_rig(body, cfg)
    setup_camera_and_lighting(cfg["ortho"])

    out_blend = ENEMIES_DIR / args.actor / f"{args.actor}_master.blend"
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(out_blend))
    print(f"Saved enemy master: {out_blend}")


if __name__ == "__main__":
    main()
