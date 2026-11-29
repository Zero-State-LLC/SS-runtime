# BP-009 upright-prop occlusion comparison

2026-11-29. Scope: test-only comparison in `WholeScenePlateExportTests`, under the accepted app-test intent and pinned `benchmark-production.md` BP-009 requirement to compare representative upright-prop occlusion. No shipping renderer, source art, canonical contract, simulation, camera framing or placement changes.

## Measured problem and source explanation

The repaired ordinary-command legal replay at tick1500 has Player root `(898.5390625,576.27734375)` and parklet dec-09 root `(872,548)`. Fresh Debug and Release whole-scene images from runtime `ee74db8`, CI46237137515, are byte-identical. In native, half-scale, grayscale and SE-right views the parklet hides the Player body while the ground cue remains visible.

`renderDecorations` promotes upright props to actor depth using `WorldProjection.depthOffset`. The parklet root sum1420 is below the Player sum1474.81640625, so it is drawn in front. `updateBuildingOcclusion` only visits registered building sprites, not upright props. This explains why the existing building-opacity treatment does not affect the parklet. Source registration is a separate investigation: a canvas or bounding-box center is not automatically an authored ground contact.

## Controlled comparison

The exporter retains all original shipping plates, then creates separate normal/Reduced Motion scenes from the same unmodified legal session. It records each upright prop's actual transformed canvas, projected root, cumulative draw depth and alpha. Eligibility is greater cumulative depth than the Player plus intersection of their projected canvases. This is a deliberately conservative comparison classifier: transparent margins can overlap, and it is **not** pixel-accurate coverage or collision geometry.

Each mode captures native, half-scale and grayscale for:

1. shipping control, all original alphas;
2. comparison-only alpha0.35 on eligible foreground-overlapping upright props;
3. restored control, exact original alphas.

No prop is hidden, moved, resized or reordered. No actor is promoted above scenery. Ground rings, fields, HUD, gameplay roots and camera stay unchanged. The test requires unchanged authoritative digest and byte-identical control/restored PNGs, and cleanup restores alpha even on an export error. Missing prop discovery fails explicitly. Metadata is additive under `propOcclusionComparisons` in the diagnostic manifest and labeled `COMPARISON_ONLY_NOT_ADOPTED`.

This does not select a production prop policy or claim that opacity0.35 fixes source registration. Native and 50% silhouette/ground interpretation must be inspected. Moving entry/exit, reversals, overlapping occluders, scene edges and full legal combat remain necessary before any production eligibility rule is accepted. The pinned building opacity is reused only as an existing comparison parameter, not silently generalized to a shipping prop contract.

## Validation boundary

Linux Swift frontend parsing and whitespace checks can validate syntax only. Both macOS app configurations must execute the exporter, retain the added PNGs and metadata, and prove restoration. The exact-head run and visual findings will be recorded with the review evidence after CI. Previously retained images are not proof this new comparison executed.
