#!/usr/bin/env python3
"""Review real artifact records; never synthesize evidence or certify performance."""
import json
import sys
from pathlib import Path
from PIL import Image, ImageDraw

root = Path(sys.argv[1])
out = Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
manifest = json.loads((root / 'manifest.json').read_text())
summary = []
for run in manifest['runs']:
    records = run['records']
    picks = {0, len(records) - 1}
    transitions = []
    for i, row in enumerate(records):
        if i == 0 or (row['phase'], row['selected']) != (records[i-1]['phase'], records[i-1]['selected']):
            picks.add(i)
            if i: picks.add(i-1)
            transitions.append({k: row[k] for k in ('index', 'tick', 'phase', 'playerWorld', 'selected', 'framePath')})
    indices = sorted(picks)
    width, height, columns = 352, 203, 4
    sheet = Image.new('RGB', (width * columns, height * ((len(indices) + columns - 1)//columns)), '#eeeeee')
    draw = ImageDraw.Draw(sheet)
    for j, i in enumerate(indices):
        row = records[i]
        image = Image.open(root / row['displayFile']).convert('RGB')
        assert image.size == (352,163)
        x, y = j % columns * width, j // columns * height
        sheet.paste(image, (x,y))
        draw.text((x+4,y+165), f"{run['id']} tick{row['tick']} {row['phase']}", fill='black')
        draw.text((x+4,y+182), f"frame {i}, selected {len(row['selected'])}, X={row['playerWorld'][0]:.2f}", fill='black')
    sheet.save(out / (run['id'] + '-transitions.png'))
    summary.append({'id':run['id'], 'records':len(records), 'captures':sum('capture' in r for r in records),
                    'firstTick':records[0]['tick'], 'lastTick':records[-1]['tick'],
                    'elapsedDisplaySeconds':records[-1]['displayTime'] - records[0]['displayTime'],
                    'distinctMoveFrames':len({r['framePath'] for r in records if r['clip'].startswith('player_move')}),
                    'selectedNames':sorted({n for r in records for n in r['selected']}),
                    'transitions':transitions})
(out / 'observed-summary.json').write_text(json.dumps(summary, indent=2)+'\n')
print(json.dumps(summary, indent=2))
