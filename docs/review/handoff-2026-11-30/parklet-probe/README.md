# Parklet source registration probe

## Result

A scale-preserving camera translation can register an **observed near-front lower-deck vertex** to `(0.5, 0.125)` without clipping mesh geometry. It cannot establish that vertex as the intended semantic placement root. The origin is near the middle of the object's height, not its ground contact. A center-of-base hypothesis clips badly. Do not promote any candidate without a source-root decision.

No tracked source, renderer, asset, contract or test was changed. All outputs are scratch-only. No network/model/paid generation was used. Blender 4.2.5 LTS background CPU execution was used because no owned warm adapter was available. Four initial renders took about 19 seconds and the feasibility render about 5 seconds.

## Exact reproducibility

`probe.py` dynamically imports the repository's existing `art/environment/render_all_props.py`, calls its reset, material and camera functions, and imports the existing GLB with no mesh transform changes. Source identity and renderer SHA-256 are in `report.json`. It retains the exact 768x384, -36 degree azimuth, 34 degree elevation, pad=1.18, 32-sample CPU Cycles baseline.

The baseline passed through the existing `postpass_env.py` is **byte-identical to the tracked parklet candidate**:

`082c50eb4fe276da4927b8d68efccb18925a88db0e746cc0ef9170b5c957208d`

## Geometry evidence

- GLB metadata: one scene, one `Mesh_0` node with mesh index 0, no extras or authored root markers. Imported matrix is identity. 60,013 vertices, 71,480 polygons, one material.
- World Z range: `[-0.3504031003, 0.3523520529]`. Thus `(0,0,0)` is not the base elevation.
- Bottom 1% height band contains 2,586 observed vertices, X range `[-0.95205897,0.91472697]`, Y range `[-0.64052999,0.55764711]`. Bottom 0.1% contains only 20 vertices on a narrow Y strip. The absolute minimum is not a stable semantic support center.
- Visual baseline is a U-shaped bench/planter with a broad deck. A center contact is a plausible placement convention, but is not authored in this source. No invisible ground vertices were inferred.
- Baseline origin projection: `(0.49650249, 0.52364236)`. Orthographic scale: `3.9833629131`.

## Candidate results

All candidates preserve the baseline orthographic scale, rotation, mesh geometry, materials and lighting. Projection coordinates use Blender bottom-left convention.

| Root hypothesis | Baseline projection XY | After registration geometry Y range | Outside-frame vertices |
|---|---|---|---:|
| Source origin | (0.49650249, 0.52364236) | [-0.32237118, 0.52508640] | 7,841 |
| Bottom-1%-band bounding center at min Z | (0.49882656, 0.36529350) | [-0.16402234, 0.68343532] | 1,872 |
| Actual minimum-Z vertex | (0.76120126, 0.38648453) | [-0.18521331, 0.66224426] | 4,769 |
| Feasible observed low-band vertex | (0.49968615, 0.18169057) | [0.01958080, 0.86703837] | 0 |

`feasibility.py` reopens the native baseline and exhaustively tests the 2,586 observed low-band vertices. **291 vertices can be registered while maintaining a four-source-pixel guard.** The feasible baseline projection region is X `[0.28183540,0.71816459]`, Y `[0.05914555,0.19085464]`. The saved witness is the feasible vertex nearest horizontal center, not an independently authored contact root.

Witness world position: `(-0.4017109871,-0.5744829774,-0.3487520814)`.
Camera translation: `(0.0361003876,0.0518145561,0.0936059952)`.
Root after translation: `(0.5,0.1250000745)`.

`verify.py` independently reopens the witness blend and verifies its target projection, unchanged scale and all-vertex guard. `reopen-validation.json` records the passing checks. Baseline, clipped base-center, feasible raw and feasible postpass images were decoded and visually inspected.

Decoded alpha bounds (Pillow top-left, exclusive max): baseline raw `(171,29,598,356)`, feasible raw `(171,51,598,377)`. Postpass bounds: baseline `(170,29,598,382)`, feasible `(170,51,598,382)`. The existing postpass adds a shadow near the lower edge in both images, so alpha bounds are not a geometric contact-root proof.

## Artifacts

- `before.blend`, `before.png`, `before-postpass.png`
- `origin_hypothesis.blend/.png`
- `bottom_band_center_hypothesis.blend/.png`
- `actual_lowest_vertex.blend/.png`
- `feasible_observed_vertex_hypothesis.blend/.png`, `feasible-postpass.png`
- `report.json`, `feasibility.json`, `reopen-validation.json`
- Reproducible scripts: `probe.py`, `feasibility.py`, `verify.py`

## Reproduce

```bash
BLENDER=/home/myslef/tools/blender-4.2/blender
REPO=/home/myslef/.gemini/antigravity/scratch/SS-runtime-arch
OUT=/home/myslef/.jcode/scratch/parklet-registration-probe
"$BLENDER" --background --factory-startup --python "$OUT/probe.py" -- "$REPO" "$OUT"
"$BLENDER" --background --factory-startup --python "$OUT/feasibility.py" -- "$OUT"
"$BLENDER" --background --factory-startup --python "$OUT/verify.py" -- "$OUT"
python3 "$REPO/art/environment/postpass_env.py" "$OUT/before.png" "$OUT/before-postpass.png" --mode prop
python3 "$REPO/art/environment/postpass_env.py" "$OUT/feasible_observed_vertex_hypothesis.png" "$OUT/feasible-postpass.png" --mode prop
```

## Decision boundary

The geometry supports a real lower-deck witness that fits at unchanged scale, not an unambiguous ground-root convention. Adopting the witness would anchor near a front edge instead of the deck center. If center-of-footprint semantics are required, the retained center candidate demonstrates that camera translation alone fails at current scale/canvas. Runtime whole-scene visual acceptance and source-root approval remain untested. Nothing here authorizes a scale change, anchor change, or production asset replacement.
