#!/usr/bin/env python3
"""Blender probe for D-133/D-135 upright prop 3D ground registration, SS-runtime#280.

Measures ALL 10 upright street props directly from 3D Blender geometry (never inferred
from sprite alpha bounds):
- 4 procedural props via unchanged `render_blender_upright_props` statements through
  each camera fit, without running production file writes. `trolley_pole` and
  `seismic_brace` are contract-registered to (0.5, 0.125); `bike_rack` and `barricade`
  preserve authored scale because pure translation to (0.5, 0.125) clips at 100% scale.
- 6 Meshy 7 GLB hero props via `MESHY_PROPS` + `mesh_ground_root(meshes)` + unchanged
  `fit_ortho_camera(..., auto_fit_root=True)`, proving exact 3D bottom-band contact
  roots, zero canvas clipping, and scale-preservation clip guards on the 5 wide/asymmetric
  Meshy props whose 3D center-ground roots cannot translate to (0.5, 0.125) without
  shrinking authored proportions.

blender --background --factory-startup --python-exit-code 1 \
  --python art/environment/check_prop_registration.py -- --check [--render-to DIR]
"""
from __future__ import annotations
import argparse
import ast
import importlib.util
import json
import subprocess
import sys
from pathlib import Path
import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

ENV_DIR = Path(__file__).resolve().parent
ASSETS = ('env_prop_trolley_pole', 'env_prop_bike_rack', 'env_prop_seismic_brace', 'env_prop_barricade')
REGISTERED = {'env_prop_trolley_pole', 'env_prop_seismic_brace'}
MESHY_PURE_TRANSLATION_CLIPS = {
    'env_prop_street_tree',
    'env_prop_hydrant_meters',
    'env_prop_bus_shelter',
    'env_prop_parklet',
    'env_prop_signal_mast',
}


def _probe_meshy_props(props, check: bool) -> list[dict]:
    records = []
    for asset, w, h in props.MESHY_PROPS:
        glb = props.SRC_DIR / f'meshy_{asset}.glb'
        assert glb.is_file(), f'Missing Meshy GLB: {glb}'
        props.reset_scene(w, h)
        bpy.ops.import_scene.gltf(filepath=str(glb))
        meshes = [o for o in bpy.data.objects if o.type == 'MESH']
        assert meshes, f'No mesh objects imported for {asset}'
        base_root = props.mesh_ground_root(meshes)
        props.fit_ortho_camera(
            meshes, w, h,
            props.CANONICAL_AZIM_DEG, props.CANONICAL_ELEV_DEG,
            ground_root=base_root, auto_fit_root=True,
        )
        bpy.context.view_layer.update()
        scene = bpy.context.scene
        root = world_to_camera_view(scene, scene.camera, Vector(base_root))
        xs, ys = [], []
        for obj in meshes:
            mw = obj.matrix_world
            for v in obj.data.vertices:
                p = world_to_camera_view(scene, scene.camera, mw @ v.co)
                xs.append(p.x * w)
                ys.append(p.y * h)
        margins = {
            'left': round(min(xs), 2),
            'right': round(w - max(xs), 2),
            'bottom': round(min(ys), 2),
            'top': round(h - max(ys), 2),
        }
        ortho_scale = scene.camera.data.ortho_scale
        if check:
            assert min(margins.values()) >= 4.0, f'{asset} clips border: {margins}'
            if asset in MESHY_PURE_TRANSLATION_CLIPS:
                try:
                    props.fit_ortho_camera(
                        meshes, w, h,
                        props.CANONICAL_AZIM_DEG, props.CANONICAL_ELEV_DEG,
                        ground_root=base_root, auto_fit_root=False,
                    )
                except ValueError as error:
                    assert 'clips at unchanged scale' in str(error), error
                else:
                    raise AssertionError(f'{asset} registration must not silently resize or clip')
        records.append({
            'assetId': asset,
            'sourceKind': 'meshy-7-glb',
            'authoredRoot3D': [round(c, 5) for c in base_root],
            'rootXY': [round(root.x, 6), round(root.y, 6)],
            'orthoScale': ortho_scale,
            'marginsPx': margins,
            'pureTranslationTo0125Safe': asset not in MESHY_PURE_TRANSLATION_CLIPS,
        })
    return records


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--render-to', type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else [])
    source = ENV_DIR / 'render_all_props.py'
    module_spec = importlib.util.spec_from_file_location('props', source)
    props = importlib.util.module_from_spec(module_spec)
    module_spec.loader.exec_module(props)
    builder = next(n for n in ast.parse(source.read_text()).body
                   if isinstance(n, ast.FunctionDef) and n.name == 'render_blender_upright_props')
    namespace = vars(props).copy()
    records = []
    active = False
    names = iter(ASSETS)
    for statement in builder.body:
        call = statement.value if isinstance(statement, ast.Expr) and isinstance(statement.value, ast.Call) else None
        function = call.func.id if call and isinstance(call.func, ast.Name) else None
        if function == 'reset_scene':
            active = True
        if not active:
            continue
        exec(compile(ast.Module(body=[statement], type_ignores=[]), str(source), 'exec'), namespace)
        if function != 'fit_ortho_camera':
            continue
        active = False
        asset = next(names)
        bpy.context.view_layer.update()
        scene = bpy.context.scene
        root = world_to_camera_view(scene, scene.camera, Vector((0, 0, 0)))
        record = {'assetId': asset, 'rootXY': [root.x, root.y],
                  'orthoScale': scene.camera.data.ortho_scale,
                  'registrationRequired': asset in REGISTERED}
        if args.check and asset in ('env_prop_bike_rack', 'env_prop_barricade'):
            w = scene.render.resolution_x
            h = scene.render.resolution_y
            try:
                props.fit_ortho_camera(namespace['objs'], w, h,
                                       props.CANONICAL_AZIM_DEG, props.CANONICAL_ELEV_DEG,
                                       pad=1.22, ground_root=(0.0, 0.0, 0.0))
            except ValueError as error:
                assert 'clips at unchanged scale' in str(error), error
            else:
                raise AssertionError(f'{asset} registration must not silently resize or clip')
        records.append(record)
        if args.render_to and asset in REGISTERED:
            args.render_to.mkdir(parents=True, exist_ok=True)
            props.render_prop_with_shadow(namespace['objs'], args.render_to / f'{asset}@4x.png')
    meshy_records = _probe_meshy_props(props, check=args.check)
    print('PROP_REGISTRATION=' + json.dumps(records), flush=True)
    print('MESHY_PROP_REGISTRATION=' + json.dumps(meshy_records), flush=True)
    assert len(records) == len(ASSETS), 'The procedural builder layout changed; update the probe explicitly.'
    assert len(meshy_records) == len(props.MESHY_PROPS), 'The Meshy prop layout changed; update the probe explicitly.'
    if args.check:
        for record in records:
            if record['registrationRequired']:
                x, y = record['rootXY']
                assert abs(x - .5) < 1e-5 and abs(y - .125) < 1e-5, record


if __name__ == '__main__':
    main()
