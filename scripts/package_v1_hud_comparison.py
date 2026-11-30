#!/usr/bin/env python3
"""Package the fixed competent boss/dense V1 HUD comparison, never acceptance.

Inputs are native legal-route packet directories. Source labels are supplied by
operator, not independently authenticated. Original manifests and selected PNGs
are copied byte-for-byte. The packet is an explicitly selected two-plate subset,
not a complete legal-route export. Requires Pillow for full PNG decoding.
"""
import argparse
import html
import json
import math
import os
from pathlib import Path
import re
import shutil
import sys
import tempfile

try:
    from PIL import Image, ImageStat
except ImportError:
    Image = ImageStat = None

from validate_legal_route import (ValidationError, digest, integer, load_json,
                                  local_file, require, sha256, text, validate_manifest)

MILESTONES = ('boss-combat', 'dense-encounter')
MANIFEST = 'legal-route-manifest.json'
LIMITS = ('Measured geometry and decoded static images only. No visual acceptance, '
          'human playability, physical qualification, motion, merge or V2/source-root gate closure. '
          'Original 36/100 BLOCK, #292 and NOT_QUALIFIED remain unchanged.')
PROVENANCE = 'Source labels are caller-supplied, not authenticated GitHub provenance.'


def number(value):
    require(type(value) in (int, float) and math.isfinite(value), 'expected finite geometry number')
    return value


def rect(value):
    require(isinstance(value, dict) and set(value) == {'x', 'y', 'width', 'height'}, 'invalid projected frame')
    result = {key: number(value[key]) for key in ('x', 'y', 'width', 'height')}
    require(result['width'] > 0 and result['height'] > 0, 'nonpositive projected frame')
    number(result['x'] + result['width'])
    number(result['y'] + result['height'])
    return result


def overlap(a, b):
    return (max(0, min(a['x'] + a['width'], b['x'] + b['width']) - max(a['x'], b['x']))
            * max(0, min(a['y'] + a['height'], b['y'] + b['height']) - max(a['y'], b['y'])))


def visibility(plate, *, required):
    evidence = plate.get('nativeHUDVisibility')
    if not evidence:
        require(not required, 'after nativeHUDVisibility is required')
        return {'status': 'NOT_RECORDED_IN_ORIGINAL_CAPTURE', 'cameraIdentity': 'NOT_RECORDED'}
    require(isinstance(evidence, dict), 'nativeHUDVisibility must be an object')
    require(evidence['schemaVersion'] == 'native-hud-visibility-001', 'unknown native HUD schema')
    require(integer(evidence['tick']) == plate['tick'] and digest(evidence['digest']) == plate['digest'],
            'native HUD tick/digest mismatch')
    require(evidence['coordinateSpace'] == '704x326 logical viewport points, top-left origin',
            'unknown geometry coordinate space')
    frames = evidence['hudProjectedFrames']
    require(isinstance(frames, dict), 'HUD frames must be object')
    frames = {text(key): rect(value) for key, value in frames.items()}
    for key in ('upgrade-badge', 'upgrade-badge-glyph', 'control-stick-base', 'control-dodge', 'control-pause'):
        require(key in frames, f'missing projected frame: {key}')
    if required:
        badge, glyph = frames['upgrade-badge'], frames['upgrade-badge-glyph']
        require(badge['x'] >= 0 and badge['y'] >= 0 and badge['x'] + badge['width'] <= 704
                and badge['y'] + badge['height'] <= 326, 'after badge outside viewport')
        require(glyph['x'] >= badge['x'] and glyph['y'] >= badge['y']
                and glyph['x'] + glyph['width'] <= badge['x'] + badge['width']
                and glyph['y'] + glyph['height'] <= badge['y'] + badge['height'], 'after glyph outside badge')
    attacks = evidence['bossAttackGeometry']
    require(isinstance(attacks, list), 'boss attack geometry must be list')
    names = set()
    measured_attacks = []
    for attack in attacks:
        name = text(attack['name'])
        require(name not in names, 'duplicate boss geometry name')
        names.add(name)
        bounds = rect(attack['projectedFrame'])
        row = dict(attack)
        for key, frame_key in [('badgeOverlapAreaPointsSquared', 'upgrade-badge'),
                               ('glyphOverlapAreaPointsSquared', 'upgrade-badge-glyph')]:
            area = number(attack[key])
            require(area >= 0 and math.isclose(area, overlap(frames[frame_key], bounds), abs_tol=1e-7),
                    'reported attack overlap differs from measured frames')
            require(not required or area == 0, 'after badge/glyph overlaps boss geometry')
        measured_attacks.append(row)
    if plate['milestone'] == 'boss-combat':
        require(bool(names) and any(name.startswith('telegraph-ring-') for name in names),
                'boss attack and ring geometry required')
        require(any(not name.startswith('telegraph-ring-') for name in names), 'boss attack geometry required')
    checks = evidence['separationChecks']
    require(isinstance(checks, list), 'separation checks must be list')
    pairs = set()
    for check in checks:
        first, second = text(check['first']), text(check['second'])
        require((first, second) not in pairs, 'duplicate separation check')
        pairs.add((first, second))
        require(first in frames and second in frames, 'separation check refers to missing frame')
        area = number(check['overlapAreaPointsSquared'])
        require(area >= 0 and math.isclose(area, overlap(frames[first], frames[second]), abs_tol=1e-7),
                'reported separation differs from measured frames')
        require(not required or area == 0, 'after HUD separation check overlaps')
    controls = ('control-stick-base', 'control-dodge', 'control-pause')
    expected = {('upgrade-badge', key) for key in controls}
    captions = sorted(key for key in frames if key.startswith('caption-'))
    for caption in captions:
        if required:
            bounds = frames[caption]
            require(bounds['x'] >= 0 and bounds['y'] >= 0
                    and bounds['x'] + bounds['width'] <= 704
                    and bounds['y'] + bounds['height'] <= 326,
                    f'after caption outside viewport: {caption}')
        expected.update((caption, other) for other in (*controls, 'upgrade-badge', 'upgrade-badge-glyph'))
    require(expected <= pairs, 'missing badge/caption separation checks')
    require(integer(evidence['visibleCaptionCount']) == len(captions), 'caption count mismatch')
    text(evidence['captionReadiness'])
    # Preserve all native fields without interpreting absence as successful coverage.
    return {'status': 'NATIVE_MEASUREMENTS_PRESENT_NOT_ACCEPTANCE', 'native': evidence,
            'recomputedAttackOverlaps': measured_attacks}


def camera_provenance(plate):
    recorded = {}
    if 'renderCamera' in plate:
        camera = plate['renderCamera']
        require(isinstance(camera, dict) and set(camera) == {'x', 'y', 'xScale', 'yScale', 'rotationRadians'},
                'invalid renderCamera')
        recorded['renderCamera'] = {key: number(value) for key, value in camera.items()}
        require(camera['xScale'] > 0 and camera['yScale'] > 0, 'invalid camera scale')
    if 'renderCrop' in plate:
        recorded['renderCrop'] = rect(plate['renderCrop'])
    return {'status': 'RECORDED' if len(recorded) == 2 else 'NOT_FULLY_RECORDED_CANNOT_ASSERT_CAMERA_IDENTITY',
            **recorded}


def selected_packet(root, source, *, after):
    require(isinstance(source, str) and re.fullmatch(r'[0-9a-f]{40}', source), 'source must be 40 lowercase hex characters')
    validation = validate_manifest(root)
    manifest_path = local_file(root, MANIFEST)
    manifest = load_json(manifest_path)
    require(sha256(manifest_path) == validation['manifestSHA256'], 'manifest changed during validation')
    runs = [run for run in manifest['runs'] if run['profile'] == 'competent']
    require(len(runs) == 1, 'exactly one competent route is required')
    run = runs[0]
    require(run['seed'] == 1 and run['upgrade'] == 'ricochetPulse' and run['scenarioSeeded'] is False,
            'comparison requires original competent seed1 Ricochet Pulse ordinary route')
    plates = {}
    for milestone in MILESTONES:
        matches = [plate for plate in run['plates'] if plate['milestone'] == milestone]
        require(len(matches) == 1, f'exactly one {milestone} plate is required')
        plate = matches[0]
        require(plate['prefix'] == f'route-competent-{milestone}', 'unexpected selected prefix')
        if milestone == 'boss-combat':
            require(plate['tick'] == 12795, 'boss comparison must retain original tick12795')
        if 'selectedUpgrade' in plate:
            require(plate['selectedUpgrade'] == run['upgrade'], 'selectedUpgrade differs from replay upgrade')
        plates[milestone] = {'capture': plate, 'visibility': visibility(plate, required=after),
                             'cameraProvenance': camera_provenance(plate)}
    return {'sourceCommit': source, 'manifestSHA256': validation['manifestSHA256'],
            'specificationCommit': manifest['specificationCommit'], 'seed': run['seed'],
            'upgrade': run['upgrade'], 'replaySHA256': validation['replaySHA256'][run['replayFile']],
            'replayFile': run['replayFile'], 'plates': plates,
            'selectedImageSHA256': {name: validation['imageSHA256'][name]
                                    for row in plates.values() for name in row['capture']['files']}}


def gallery(report):
    escape = html.escape
    parts = ['<!doctype html><html lang="en"><meta charset="utf-8">',
             '<meta name="viewport" content="width=device-width,initial-scale=1">',
             '<title>V1 HUD comparison, not acceptance</title>',
             '<style>body{font:16px system-ui;background:#121920;color:#edf2f5;margin:24px}'
             '.pair{display:flex;flex-wrap:wrap;gap:20px}figure{margin:0}img{width:704px;max-width:100%;height:auto}'
             'pre{white-space:pre-wrap;overflow-wrap:anywhere}a{color:#9ad8ff}</style>',
             '<h1>V1 fixed-route HUD comparison, not acceptance</h1>',
             '<p>' + escape(PROVENANCE) + '</p><p>' + escape(LIMITS) + '</p>',
             '<p>Images shown at equal 704-point logical width, original backing densities retained.</p>',
             '<a href="comparison.json">Provenance, identity checks and native measured bounds</a>']
    for side in ('before', 'after'):
        packet = report[side]
        parts.append('<p>' + escape(side) + ' manifest SHA256: <code>' + packet['manifestSHA256']
                     + '</code><br>Competent replay SHA256: <code>' + packet['replaySHA256'] + '</code></p>')
    for milestone in MILESTONES:
        parts.append('<h2>' + escape(milestone) + '</h2><div class="pair">')
        for side in ('before', 'after'):
            packet = report[side]
            plate = packet['plates'][milestone]
            capture = plate['capture']
            image = next(name for name in capture['files'] if name.endswith('-native-704x326.png'))
            parts.append('<figure><figcaption>' + escape(side) + ' · source ' + escape(packet['sourceCommit'])
                         + ' · tick ' + str(capture['tick']) + ' · pixels ' + escape(capture['backingPixels'])
                         + '</figcaption><img src="' + escape(side + '/' + image, quote=True)
                         + '" alt="' + escape(side + ' ' + milestone, quote=True) + '">')
            parts.append('<p>Snapshot digest: <code>' + capture['digest'] + '</code><br>Native PNG SHA256: <code>'
                         + packet['fileSHA256'][image] + '</code></p>')
            attacks = plate['visibility'].get('recomputedAttackOverlaps', [])
            if attacks:
                parts.append('<ul>')
                for attack in attacks:
                    parts.append('<li>' + escape(attack['name']) + ': badge overlap '
                                 + str(attack['badgeOverlapAreaPointsSquared']) + ', glyph overlap '
                                 + str(attack['glyphOverlapAreaPointsSquared']) + ' logical points²</li>')
                parts.append('</ul>')
            else:
                parts.append('<p>Boss overlap metrics not recorded/applicable in this capture. Not a zero-overlap assertion.</p>')
            parts.append('<pre>' + escape(json.dumps({'visibility': plate['visibility'],
                                                      'cameraProvenance': plate['cameraProvenance']},
                                                     indent=2, allow_nan=False)) + '</pre>')
            for name in capture['files']:
                parts.append('<a href="' + escape(side + '/' + name, quote=True) + '">' + escape(name) + '</a><br>')
            parts.append('</figure>')
        parts.append('</div>')
    return '\n'.join(parts + ['</html>'])


def package_comparison(before_root, after_root, destination, *, before_source, after_source):
    require(Image is not None, 'Pillow is required for PNG decoding')
    roots = {'before': Path(before_root).resolve(), 'after': Path(after_root).resolve()}
    destination = Path(destination).absolute()
    require(not os.path.lexists(destination), 'destination already exists; refusing overwrite')
    report = {'schemaVersion': 'v1-hud-comparison-001', 'status': 'STATIC_COMPARISON_NOT_ACCEPTANCE',
              'scope': 'selected competent boss/dense plates, not a complete legal-route packet',
              'provenance': PROVENANCE, 'limits': LIMITS}
    for side, source in [('before', before_source), ('after', after_source)]:
        report[side] = selected_packet(roots[side], source, after=side == 'after')
    for key in ('specificationCommit', 'seed', 'upgrade', 'replaySHA256'):
        require(report['before'][key] == report['after'][key], f'before/after {key} mismatch')
    report['identityChecks'] = {}
    for milestone in MILESTONES:
        before = report['before']['plates'][milestone]
        after = report['after']['plates'][milestone]
        for key in ('tick', 'digest', 'logicalViewport', 'objectiveNode', 'setupKind', 'outcome'):
            require(before['capture'][key] == after['capture'][key], f'{milestone} {key} mismatch')
        camera_before, camera_after = before['cameraProvenance'], after['cameraProvenance']
        camera_check = 'NOT_RECORDED_CANNOT_ASSERT_CAMERA_IDENTITY'
        if camera_before['status'] == camera_after['status'] == 'RECORDED':
            require(camera_before == camera_after, f'{milestone} camera geometry mismatch')
            camera_check = 'RECORDED_EQUAL'
        report['identityChecks'][milestone] = {
            'tickDigestReplayUpgrade': 'MATCH', 'camera': camera_check,
            'cameraCodeIdentityScope': 'Not independently checked by this tool. Source SHAs are operator labels; '
                                       'matched immutable replay/digest does not establish camera-code equality.'}
    destination.parent.mkdir(parents=True, exist_ok=True)
    try:
        with tempfile.TemporaryDirectory(prefix='.v1-hud-staging-', dir=destination.parent) as temporary:
            stage = Path(temporary) / 'packet'
            stage.mkdir()
            for side in ('before', 'after'):
                target = stage / side
                target.mkdir()
                packet = report[side]
                names = [MANIFEST, packet['replayFile']]
                for plate in packet['plates'].values():
                    names.extend(plate['capture']['files'])
                packet['fileSHA256'] = {}
                for name in names:
                    source = local_file(roots[side], name)
                    expected = sha256(source)
                    if name == MANIFEST:
                        require(expected == packet['manifestSHA256'], 'manifest changed before copy')
                    if name == packet['replayFile']:
                        require(expected == packet['replaySHA256'], 'replay changed before copy')
                    if name.endswith('.png'):
                        require(expected == packet['selectedImageSHA256'][name], 'image changed before copy')
                    shutil.copyfile(source, target / name)
                    require(sha256(target / name) == expected == sha256(source), 'input changed during copy')
                    packet['fileSHA256'][name] = expected
                    if name.endswith('.png'):
                        with Image.open(target / name) as image:
                            require(image.format == 'PNG', f'not PNG: {name}')
                            image.verify()
                        with Image.open(target / name) as image:
                            image.load()
                            require(max(ImageStat.Stat(image.convert('RGB')).var) > 0, f'blank PNG: {name}')
            (stage / 'comparison.json').write_text(json.dumps(report, indent=2, sort_keys=True, allow_nan=False) + '\n', encoding='utf-8')
            (stage / 'index.html').write_text(gallery(report), encoding='utf-8')
            require(not os.path.lexists(destination), 'destination already exists; refusing overwrite')
            stage.rename(destination)
    except (OSError, ValueError, SyntaxError) as error:
        raise ValidationError(f'comparison could not be packaged: {error}') from error
    return report


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('before_root')
    parser.add_argument('after_root')
    parser.add_argument('destination')
    parser.add_argument('--before-source', required=True)
    parser.add_argument('--after-source', required=True)
    args = parser.parse_args(argv)
    try:
        report = package_comparison(args.before_root, args.after_root, args.destination,
                                    before_source=args.before_source, after_source=args.after_source)
    except (ValidationError, OSError, KeyError, TypeError, OverflowError, RecursionError) as error:
        print(f'INVALID: {error}', file=sys.stderr)
        return 1
    print(json.dumps({'status': report['status'], 'identityChecks': report['identityChecks']}, indent=2))
    return 0


if __name__ == '__main__':
    sys.exit(main())
