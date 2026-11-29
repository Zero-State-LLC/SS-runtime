# D-133 scale-preserving prop registration repair (#280)

Date: 2026-11-29 UTC. Contracts: D-104/BP-007, D-133, `arena-presentation-001`, `presentation-assets-004`.

## Scope

Only the procedural trolley pole and seismic brace PNGs change. Their existing authored source root `(0,0,0)` lies on the minimum world Z=0 plane. The source camera now translates to project that root to the existing `(0.5,0.125)` presentation anchor. Geometry, lighting, canvas dimensions, orthographic scale, runtime placement and gameplay remain unchanged. The six delivered copies (candidate, RuntimeAssets and spriteatlas for each asset) are synchronized.

| Asset | Old root Y | New root Y | Preserved ortho scale | Canvas |
|---|---:|---:|---:|---|
| trolley pole | 0.103776 | 0.125 | 4.828309059143066 | 128x640 |
| seismic brace | 0.129627 | 0.125 | 3.218318462371826 | 256x512 |

The original builders were rerendered before correction and byte-matched the former shipping files. Registered rerenders byte-match the new canonical catalog hashes. Both corrected PNGs have transparent outer borders. `fit_ortho_camera` rejects projected geometry within four source pixels of a boundary rather than silently changing scale or clipping artwork.

SS-specs commit `5d559319fc54ff5d42b468c2f1ab40cf5a23e38c` records the two new hashes and bounded provenance. It was committed and pushed before this dependent runtime change. Its exact-head validation passed. The four runtime pin locations now agree. This remains a stacked candidate adoption, not a claim that the specification branch has merged.

## Reproduction

Use Blender 4.2.5 LTS and the existing Python/Pillow/NumPy environment:

```bash
export SS_BLENDER=/path/to/blender
python3 -m unittest discover -s art/environment -p 'test_*.py' -v
"$SS_BLENDER" --background --factory-startup --python-exit-code 1 \
  --python art/environment/check_prop_registration.py -- --check
bash scripts/spec_parity.sh
```

The new source regression executes the unchanged procedural builder statements, measures both roots against the actual placement anchors, asserts exact original orthographic scales, rerenders and compares catalog hashes. It also requires the bike rack's attempted unchanged-scale registration to fail. A missing Blender executable is an explicit failure, not a skip. The existing environment suite still checks all 36 delivered assets and hashes.

Local environment tests (4), runtime audit guards (5), architecture governance tests (6), spec-parity isolation tests (2), byte parity and whitespace checks passed. The full-family pipeline and current-source Swift suite are recorded in the integration evidence separately. macOS CI and fresh shipping-renderer plates are required before claiming the integrated build is verified.

## Deliberately unresolved

The bike rack's center-ground root projects near Y=0.345730. Registration at its existing scale clips the canvas. An isolated candidate can fit only by changing scale substantially (about 0.4076 of the original). That candidate is not adopted. Meshy props have no reviewed authored contact-root evidence. These remain under #280, not silently declared fixed by a two-asset repair.

Private measurement evidence is retained under `/home/myslef/.jcode/scratch/ss-visual-verification/registration/`: before/after JSON, reopened Blender checkpoints, baseline and registered renders, and verification results. The committed source probe makes the adopted correction reproducible without those private files.

This repair does not confer fresh visual-owner sign-off, complete whole-scene registration acceptance, or physical iPhone D-020/D-021 acceptance. Capture setup repairs and their separate validation boundary are documented in `d104-capture-repair.md`.
