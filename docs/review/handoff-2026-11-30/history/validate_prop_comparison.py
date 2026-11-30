#!/usr/bin/env python3
"""Check BP-009 comparison controls, restoration, metadata and bounded pixel changes."""
import json
import sys
from pathlib import Path
from PIL import Image, ImageChops

root = Path(sys.argv[1])
prior = Path(sys.argv[2]) if len(sys.argv) > 2 else None
manifest = json.loads((root / 'manifest.json').read_text())
comparisons = manifest['propOcclusionComparisons']
assert len(comparisons) == 2
assert {row['reducedMotion'] for row in comparisons} == {True, False}
for row in comparisons:
    assert row['status'] == 'COMPARISON_ONLY_NOT_ADOPTED'
    assert row['tick'] == 1500
    assert row['digest'] == '0da84d57869cf45436ba06cff8656d30c790e94ac67c8daf1e946c7935136bfe'
    assert row['candidateAlpha'] == .35
    chosen = [p for p in row['props'] if p['foregroundCanvasOverlap']]
    assert chosen, 'Expected actual overlap at this exact historical replay and asset revision'
    for prop in chosen:
        assert prop['effectiveDepth'] > row['playerEffectiveDepth']
    prefix = '06-prop-occlusion-' + ('reduced-motion' if row['reducedMotion'] else 'normal')
    for size in ['native', 'half', 'grayscale']:
        control = root / f'{prefix}-shipping-control-{size}.png'
        restored = root / f'{prefix}-restored-control-{size}.png'
        candidate = root / f'{prefix}-candidate-alpha035-{size}.png'
        assert control.read_bytes() == restored.read_bytes(), f'Not exactly restored: {size}'
        a = Image.open(control).convert('RGB')
        b = Image.open(candidate).convert('RGB')
        assert a.size == b.size
        box = ImageChops.difference(a, b).getbbox()
        assert box is not None, f'Comparison did not change pixels: {size}'
        print(prefix, size, 'changed pixel bbox', box)
    print('Selected foreground overlaps:', [p['name'] for p in chosen])
    print('Player root/canvas:', row['playerSceneRoot'], row['playerSceneCanvas'])
if prior:
    for file in prior.glob('*.png'):
        assert (root / file.name).read_bytes() == file.read_bytes(), f'Shipping or prior comparison changed: {file.name}'
    print('All prior shipping and existing comparison PNGs unchanged byte-for-byte')
print('PASS: comparison execution and exact restoration. This does not certify source roots or production occlusion policy.')
