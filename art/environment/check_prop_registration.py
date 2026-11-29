#!/usr/bin/env python3
"""Blender probe for D-133 procedural ground registration, SS-runtime#280.

Execute unchanged geometry-builder statements through each camera fit, without
running their production file writes. The rack remains diagnostic-only because
registering its source root would require a separately reviewed scale change.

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
ASSETS = ('env_prop_trolley_pole', 'env_prop_bike_rack', 'env_prop_seismic_brace')
REGISTERED = {'env_prop_trolley_pole', 'env_prop_seismic_brace'}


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
        if args.check and asset == 'env_prop_bike_rack':
            try:
                props.fit_ortho_camera(namespace['objs'], 384, 192, -35.0, 34.0,
                                       pad=1.22, ground_root=(0.0, 0.0, 0.0))
            except ValueError as error:
                assert 'clips at unchanged scale' in str(error), error
            else:
                raise AssertionError('Rack registration must not silently resize or clip')
        records.append(record)
        if args.render_to and asset in REGISTERED:
            args.render_to.mkdir(parents=True, exist_ok=True)
            raw = args.render_to / f'{asset}-raw.png'
            scene.render.filepath = str(raw)
            bpy.ops.render.render(write_still=True)
            subprocess.run(['python3', str(ENV_DIR / 'postpass_env.py'), str(raw),
                            str(args.render_to / f'{asset}@4x.png'), '--mode', 'prop'], check=True)
    print('PROP_REGISTRATION=' + json.dumps(records), flush=True)
    assert len(records) == len(ASSETS), 'The procedural builder layout changed; update the probe explicitly.'
    if args.check:
        for record in records:
            if record['registrationRequired']:
                x, y = record['rootXY']
                assert abs(x - .5) < 1e-5 and abs(y - .125) < 1e-5, record


if __name__ == '__main__':
    main()
