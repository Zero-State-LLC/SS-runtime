#!/usr/bin/env python3
"""Decode and package a legal-route evidence packet for human review.

Requires Pillow. Source/run labels are supplied by the operator, not authenticated
against GitHub. Download the exact run first and retain its artifact metadata.
No simulation replay, visual acceptance or physical performance is certified.
"""
import argparse
import html
import json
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

from validate_legal_route import ValidationError, load_json, require, validate_manifest

LIMITS = "No simulation replay, visual acceptance, motion, touch response or physical performance certification."
PROVENANCE = "Caller-supplied source/run labels, not independently authenticated GitHub provenance."


def gallery(manifest, report):
    escape = html.escape
    parts = [
        '<!doctype html><html lang="en"><meta charset="utf-8">',
        '<meta name="viewport" content="width=device-width, initial-scale=1">',
        '<title>Legal route evidence</title>',
        '<style>body{background:#121920;color:#e5edf3;font:16px system-ui;margin:2rem;line-height:1.5}'
        'img{max-width:100%;height:auto}article{border-top:1px solid #53616c;margin:2rem 0}'
        'a{color:#93d8ff;overflow-wrap:anywhere}small{display:block}</style><main>',
        '<h1>Legal route evidence, not acceptance</h1>',
        f'<p>Source {escape(report["sourceCommit"])} · hosted run {escape(report["hostedRun"])}'
        f' · {escape(report["configuration"])}</p>',
        f'<p>{escape(PROVENANCE)}</p><p>{escape(LIMITS)}</p>',
        '<p>Missing milestones: ' + escape(', '.join(report['missingMilestones']) or 'none in snapshot census') + '</p>',
        '<p><a href="validation.json">File identities and limits</a> · '
        '<a href="legal-route-manifest.json">Capture manifest</a></p>',
    ]
    for run in manifest['runs']:
        parts.append(f'<h2>{escape(run["profile"])}: {escape(run["outcome"])} · tick {run["tick"]}</h2>')
        parts.append('<p>Missing: ' + escape(', '.join(run['missingMilestones']) or 'none') + '</p>')
        parts.append(f'<a href="{escape(run["replayFile"], quote=True)}">Serialized commands</a>')
        for plate in sorted(run['plates'], key=lambda row: (row['tick'], row['milestone'])):
            parts.append(f'<article><h3>{escape(plate["milestone"])} · tick {plate["tick"]}</h3>')
            parts.append('<small>' + escape(plate['visibilityQualification']) + '</small>')
            for name in plate['files']:
                safe = escape(name, quote=True)
                if name.endswith('-native-704x326.png'):
                    parts.append(f'<img loading="lazy" src="{safe}" alt="{escape(plate["milestone"], quote=True)}">')
                else:
                    parts.append(f'<a href="{safe}">{escape(name)}</a><br>')
            parts.append('</article>')
    return '\n'.join(parts + ['</main></html>'])


def package_packet(packet_root, destination, *, source_commit, run_id, configuration, require_complete=False):
    require(isinstance(source_commit, str) and re.fullmatch(r'[0-9a-f]{40}', source_commit),
            'source_commit must be exactly 40 lowercase hex characters')
    require(isinstance(run_id, str) and re.fullmatch(r'[1-9][0-9]*', run_id), 'run_id must be a positive decimal string')
    require(configuration in {'Debug', 'Release'}, 'configuration must be Debug or Release')
    require(Image is not None, 'Pillow is required for PNG decoding')
    root = Path(packet_root).resolve()
    destination = Path(destination).absolute()
    require(not os.path.lexists(destination), 'destination already exists; refusing overwrite')
    original = validate_manifest(root)
    require(not require_complete or not original['missingMilestones'], 'packet has missing milestones')
    names = ['legal-route-manifest.json', *original['imageSHA256'], *original['replaySHA256']]
    destination.parent.mkdir(parents=True, exist_ok=True)
    try:
        with tempfile.TemporaryDirectory(prefix='.legal-route-staging-', dir=destination.parent) as temporary:
            stage = Path(temporary) / 'packet'
            stage.mkdir()
            for name in names:
                shutil.copyfile(root / name, stage / name)
            report = validate_manifest(stage)
            require(report == original, 'packet changed during copy; file identities differ')
            for name in report['imageSHA256']:
                with Image.open(stage / name) as image:
                    require(image.format == 'PNG', f'not PNG: {name}')
                    image.verify()
                with Image.open(stage / name) as image:
                    image.load()
                    require(max(ImageStat.Stat(image.convert('RGB')).var) > 0, f'blank PNG: {name}')
            report.update(result='PNG_FILES_DECODED_NOT_ACCEPTANCE', decodedImages=len(report['imageSHA256']),
                          sourceCommit=source_commit, hostedRun=run_id, configuration=configuration,
                          provenance=PROVENANCE, limits=LIMITS)
            manifest = load_json(stage / 'legal-route-manifest.json')
            (stage / 'validation.json').write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
            (stage / 'index.html').write_text(gallery(manifest, report), encoding='utf-8')
            require(not os.path.lexists(destination), 'destination already exists; refusing overwrite')
            stage.rename(destination)
    except (OSError, SyntaxError, ValueError) as error:
        if isinstance(error, ValidationError):
            raise
        raise ValidationError(f'packet could not be packaged: {error}') from error
    return report


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('packet_root')
    parser.add_argument('destination')
    parser.add_argument('--source', required=True)
    parser.add_argument('--run', required=True)
    parser.add_argument('--configuration', required=True)
    parser.add_argument('--require-complete', action='store_true')
    args = parser.parse_args(argv)
    try:
        report = package_packet(args.packet_root, args.destination, source_commit=args.source,
                                run_id=args.run, configuration=args.configuration,
                                require_complete=args.require_complete)
    except (ValidationError, OSError, KeyError, TypeError, OverflowError, RecursionError) as error:
        print(f'INVALID: {error}', file=sys.stderr)
        return 1
    print(json.dumps({key: value for key, value in report.items()
                      if key not in {'imageSHA256', 'replaySHA256'}}, indent=2))
    return 0


if __name__ == '__main__':
    sys.exit(main())
