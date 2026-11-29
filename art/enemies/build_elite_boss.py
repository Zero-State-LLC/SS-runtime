#!/usr/bin/env python3
"""Build canonical Blender 4.2.5 LTS masters for Elite (improperSearchDaemon) & Boss (algorithmicModerate) (D-132)."""
from __future__ import annotations

import argparse
import math
import sys
from pathlib import Path
import bpy
import mathutils

ENEMIES_DIR = Path(__file__).resolve().parent

CONFIGS: dict[str, dict] = {
    "improperSearchDaemon": {"res": 320, "height": 2.04, "ortho": 2.55, "arm_x": 0.28},
    "algorithmicModerate": {"res": 384, "height": 2.38, "ortho": 3.05, "arm_x": 0.34},
}


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--actor", choices=list(CONFIGS.keys()), required=True)
    return p.parse_args(argv)


def reset_scene(res: int) -> None:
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
    scene.render.resolution_x = res
    scene.render.resolution_y = res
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
            hsv.inputs["Saturation"].default_value = 1.10
            hsv.inputs["Value"].default_value = 0.94
            links.new(src_socket, hsv.inputs["Color"])
            ao = nodes.new("ShaderNodeAmbientOcclusion")
            ao.samples = 16
            ao.inputs["Distance"].default_value = 0.28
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


def point_seg_dist(p: mathutils.Vector, a: mathutils.Vector, b: mathutils.Vector) -> float:
    ab = b - a
    denom = ab.length_squared
    if denom < 1e-8:
        return (p - a).length
    t = max(0.0, min(1.0, (p - a).dot(ab) / denom))
    return (p - (a + ab * t)).length


def main() -> None:
    args = parse_args()
    cfg = CONFIGS[args.actor]
    reset_scene(cfg["res"])

    glb = ENEMIES_DIR / args.actor / "sources" / f"meshy_{args.actor}.glb"
    bpy.ops.import_scene.gltf(filepath=str(glb))
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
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
    body.location = (-0.5 * (min_x + max_x) * scale, -0.5 * (min_y + max_y) * scale, -min_z * scale)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    apply_painterly_d124_shader(body)

    # 15-bone burly humanoid rig
    arm_data = bpy.data.armatures.new("EnemyRigData")
    arm_obj = bpy.data.objects.new("EnemyRig", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_bone(name, head, tail, parent=None, connected=False):
        b = eb.new(name)
        b.head = head
        b.tail = tail
        if parent:
            b.parent = eb[parent]
            b.use_connect = connected
        return b

    s = cfg["height"] / 1.80
    ax = cfg["arm_x"]
    add_bone("root", (0.0, 0.0, 0.0), (0.0, 0.0, 0.22))
    add_bone("pelvis", (0.0, 0.0, 0.86 * s), (0.0, 0.0, 1.02 * s), "root")
    add_bone("spine", (0.0, 0.0, 1.02 * s), (0.0, 0.0, 1.32 * s), "pelvis", True)
    add_bone("chest", (0.0, 0.0, 1.32 * s), (0.0, 0.0, 1.48 * s), "spine", True)
    add_bone("head", (0.0, 0.0, 1.48 * s), (0.0, 0.0, 1.76 * s), "chest", True)
    add_bone("upper_arm_R", (-ax, 0.0, 1.34 * s), (-ax - 0.16, 0.0, 1.10 * s), "chest")
    add_bone("forearm_R", (-ax - 0.16, 0.0, 1.10 * s), (-ax - 0.30, -0.02, 0.86 * s), "upper_arm_R", True)
    add_bone("upper_arm_L", (ax, 0.0, 1.34 * s), (ax + 0.16, 0.0, 1.10 * s), "chest")
    add_bone("forearm_L", (ax + 0.16, 0.0, 1.10 * s), (ax + 0.30, -0.02, 0.86 * s), "upper_arm_L", True)
    add_bone("thigh_R", (-0.13 * s, 0.0, 0.84 * s), (-0.14 * s, -0.01, 0.44 * s), "pelvis")
    add_bone("shin_R", (-0.14 * s, -0.01, 0.44 * s), (-0.15 * s, 0.02, 0.08 * s), "thigh_R", True)
    add_bone("thigh_L", (0.13 * s, 0.0, 0.84 * s), (0.14 * s, -0.01, 0.44 * s), "pelvis")
    add_bone("shin_L", (0.14 * s, -0.01, 0.44 * s), (0.15 * s, 0.02, 0.08 * s), "thigh_L", True)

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
            if "arm" in bname:
                # Keep shoulder-mounted Captain Camera & backpack attached to chest, never arms!
                if abs(p.x) < ax + 0.02 or p.z < 0.58 * s or p.z > 1.44 * s:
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
        raw_w = [(1.0 / ((d + 0.028) ** 3), bname) for d, bname in top]
        total = sum(w for w, _ in raw_w)
        for w, bname in raw_w:
            if w / total >= 0.01:
                body.vertex_groups[bname].add([v.index], w / total, "REPLACE")

    # Lighting + 45-deg orthographic camera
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
    cam_data.ortho_scale = cfg["ortho"]
    cam_obj = bpy.data.objects.new("SpriteCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    z_look = (0.375 * cfg["ortho"]) / math.cos(math.radians(45.0))
    dist = 8.0
    cam_obj.location = (0.0, -dist, z_look + dist)
    direction = mathutils.Vector((0.0, 0.0, z_look)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

    out_blend = ENEMIES_DIR / args.actor / f"{args.actor}_master.blend"
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(out_blend))
    print(f"Saved Elite/Boss master: {out_blend}")


if __name__ == "__main__":
    main()
