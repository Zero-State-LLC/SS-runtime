# D-104 / D-133 integration verification at ee74db8

Date: 2026-11-29 UTC. Runtime PR #277 head `ee74db8154c22f4e17daa288737115020bd8e122`. Specification PR #118 head/pin `5d559319fc54ff5d42b468c2f1ab40cf5a23e38c`. Both pushed, neither merged by this session.

## Delivered corrections

- Source-camera registration for known trolley pole and seismic brace roots, preserving exact ortho scale, canvas, geometry and placements. Six synchronized PNG copies and two canonical hash changes.
- Full command-axis steering in whole-scene setup, ordinary competent-pilot legal replay bounded to 1800 ticks, explicit readiness guards before every bounded capture.
- Diagnostic schema002 with snapshot population names and staged-versus-ordinary setup metadata.
- Source rerender/registration regression, app amplitude and fail-closed regressions, committed reports and durable debugging learning.

## Local verification

All **20 art tests** passed (4 Player,4 Camera,8 enemies,4 environment). The environment regression invokes Blender4.2.5 LTS, checks both roots against real placement anchors, preserves original scales, rerenders exact catalog bytes and rejects the rack's unchanged-scale clipping. **13 audit/governance/isolation tests** and spec byte parity passed. Current-source full Linux Swift6.2.4 run passed **889 tests / 131 suites**,120.928 seconds. No core/test fixture edits were made. The previously reproduced intermittent creationDate precondition defect #278 remains open despite this passing run.

Logs: `ee74db8-art-tests.log`, `ee74db8-parity-guards.log`, `ee74db8-swift-test.log`.

## Fresh iOS Release evidence

CI run `46237137515`, Release job `141265549097` succeeded including shipping build without test hooks. Its artifact is retained intact under `ee74db8-release/`. `xcodebuild.log` lines2293-2296 confirm both new regressions ran and passed, line2303 confirms whole-scene export, line2314 confirms **138 app tests** passed. `validate_repaired_capture.py` passes against the manifest and all referenced PNGs.

| Scene | Tick | Snapshot state | Digest |
|---|---:|---|---|
| quiet corridor | 86 | 3 enemies,2 aware,0 projectiles | `f582fa87aace23b53405ffe587736f4899c5131a3162763f42c1c56750ae57c8` |
| ordinary legal M-A | 1500 | 3 aware enemies,1 friendly projectile | `0da84d57869cf45436ba06cff8656d30c790e94ac67c8daf1e946c7935136bfe` |
| staged dense Lockdown | 127 | 10 aware enemies,1 mine,1 friendly projectile | `4014ff762f55df38708ca228665ab81a137eab491ee17a872d92a8176e4774ed` |

The legal digest exactly matches the independent scratch replay. This closes the reproduction loop for setup state, not visual acceptance. Manifest explicitly remains `CAPTURED_AWAITING_OWNER_ACCEPTANCE`.

## Fresh visual inspection

Inspected quiet native, legal native/half/grayscale, dense native/half/grayscale, and legal SE-right. The legal Player body is hidden by the central parklet/bench artwork while the ground cue remains visible. Enemy silhouettes overlap near the upper HUD. Dense presents the Player, a projectile and several actors, but does not establish that all10 snapshot enemies are independently reviewable on screen. This is observed composition/occlusion evidence, not a proven root-cause claim about depth implementation. Correct state predicates alone do not solve it.

No renderer camera movement, prop hiding, sprite shrinking, gameplay change, forced legal encounter, teleport or visual acceptance override was used to conceal this. Follow-up posted to existing #279 (comment7252534903), with #133/#249 as related broader scope. #280 partial registration repair recorded in comment7252535067. Both defects remain open.

Same conservative HUD exclusions and BP-011 measurement method as the prior report, recorded in `ee74db8-palette-report.json`:

| Scene | Mean luminance | Mean chroma | Proposed-band flags |
|---|---:|---:|---|
| quiet | 85.9 | 8.9 | none |
| legal | 91.7 | 8.9 | none |
| dense | 81.4 | 9.7 | none |

Reproduce: `python3 measure_masked.py --family ee74db8-release=ee74db8154c22f4e17daa288737115020bd8e122 --output ee74db8-palette-report.json`. Palette agreement does not imply silhouette, registration or occlusion acceptance.

## Remaining gates

At 07:44 UTC all five exact-head CI jobs passed. Debug ran **144 app tests**, including both new regressions, and Release ran **138**. Both artifact manifests pass `validate_repaired_capture.py`. A recursive byte comparison of their entire `ss-whole-scene-plates/` directories found no differences, so the observed crop/occlusion issues reproduce in both configurations. Final CI metadata is retained in `ee74db8-ci.json`. The `device-sitting` CI job is automated probe coverage, not physical iPhone acceptance.

The rack requires a separately reviewed source/scale decision. Meshy contact roots remain unreviewed. Whole-scene occlusion/composition, owner sign-off, physical D-020/D-021, draft/approval gates and specification-main adoption remain open. No merges, issue closures, protection bypasses or paid asset-generation calls were performed.
