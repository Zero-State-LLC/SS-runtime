# D-104 whole-scene capture setup repair (#279)

Date: 2026-11-29 UTC. Scope: `AppTests/WholeScenePlateExportTests.swift` and this note only. This is a test-capture repair, not a gameplay, renderer-framing, specification, CI, or visual-acceptance change.

## Cause and bounded repair

The former helper normalized movement to 1,000, but `PlayerCommand.axisMaximum` is 32,767. The original seed-1 legal route therefore ended at tick700 at (229.9375, 253.171875), with no active M-A, three unaware enemies and no projectile. Its digest (`c577d1a3061edc1d0359a36e5ea46ca1b9d850f27997dba7a66a353ea2d0ab81`) matches the archived iOS legal plate exactly. All 700 measured displacements were unblocked. The exporter then wrote a plate despite never satisfying its own exit condition.

The helper now uses `Double(PlayerCommand.axisMaximum)`. The legal setup uses the existing `SurveillanceAutopilot.ProbePilot(profile: .competent, arena: ...)`, already linked to the app-test target in `project.yml`. It sends movement, dodge and optional Ricochet selection through ordinary `GameSession` inputs. It does not use scenario hooks, force encounters, move the Player directly, restore health or alter timing. The route is bounded to 1,800 calls to `step()` and must satisfy all of these before rendering:

- M-A activated and not completed.
- Player exact X at least 860.
- At least three aware snapshot enemies.
- At least one friendly snapshot projectile, not merely a hostile projectile.

Every bounded steering setup in this file now throws `CaptureSetupError` before rendering if its readiness condition is absent. The dense readiness gate retains at least five enemies, a mine, and a telegraph or projectile, and additionally requires active M-C and Lockdown. The dense setup remains explicitly **staged**: its pre-existing scenario hooks complete M-A/M-B, choose Ricochet, position the Player, force Lockdown, activate the final M-C wave, and restore Integrity. It is not evidence of an ordinary-command legal playthrough. Existing filenames remain stable.

## Measured setup implications

Private scratch probe: `/home/myslef/.jcode/scratch/ss-legal-route-probe/`. Sources/resources are the prior unchanged core/autopilot copy. `./run.sh setups` reproduces the corrected steering setups, including the existing dense scenario hooks, through `Simulation.step(command:)`. This is not the UIKit/SpriteKit runtime.

| Setup | Budget | First ready tick | Exact Player position | Evidence |
|---|---:|---:|---|---|
| Quiet corridor | 110 | 86 | (462.3984375, 355.8828125) | Hidden, 3 snapshot enemies, no projectile |
| Player/Gate P comparisons | 95 | 80 | (441.29296875, 344.45703125) | X >= 440 |
| Camera comparison | 110 | 95 | (492.87109375, 375.078125) | X >= 490 |
| Staged dense Lockdown | 220 | 127 | (1614.51953125, 838.05859375) | Lockdown, 10 enemies, 1 mine, 1 projectile, 0 telegraphs |
| Ordinary legal competent pilot | 1800 | 1500 | (898.5390625, 576.27734375) | Active M-A, 3 aware enemies, 1 friendly projectile, Integrity 150 |

The legal tick1500 digest is `0da84d57869cf45436ba06cff8656d30c790e94ac67c8daf1e946c7935136bfe`. The previous full replay and repeat were byte-identical. No upgrade was pending before that capture. The 1,800-tick bound intentionally replaces the unsuccessful 700-tick route, rather than claiming the new route fits the former budget. Correcting the shared helper changes the comparison capture positions too, so those plates must be freshly reviewed.

Evidence: scratch `setups.jsonl`, `build.log`, `trace.jsonl`, `trace-repeat.jsonl`, `validation.log`, plus `/home/myslef/.jcode/scratch/ss-legal-route-probe.md`. Scratch build issues while adding scenario hooks were resolved with `@testable import SurveillanceCore`, matching the existing app-test access. No copied core implementation was changed.

## Diagnostics and honest framing

A tracked repository search found the old diagnostic schema and visibility field names only in this exporter, with no tracked consumer to migrate. Diagnostic schema is now `whole-scene-plates-002`. `enemiesVisible`, `minesVisible`, and `projectilesVisible` become `snapshotEnemyCount`, `snapshotMineCount`, and `snapshotProjectileCount`. Additional aware/friendly counts, `populationScope`, and `setupKind` clarify their meaning. This does not change a core contract version. External consumers of the old diagnostic JSON must adapt explicitly.

At the legal capture the three enemy centers are (989.578125,754.78515625), (1026.12890625,772.265625), and (1024.6171875,779.40234375), while the Player is at (898.5390625,576.27734375). These are authoritative world coordinates, not a statement that all three complete silhouettes are visible in the rendered crop. `WorldProjection` rotates and compresses the ground plane. Camera follow, sprite extents, HUD occlusion, and the distinct native/SE crop sizes still govern visibility. Likewise, a Camera `fieldVisible` flag is not a crop-intersection measurement. This repair neither moves the camera nor guarantees a municipal Camera, every enemy, or every hazard is on-screen. No visual-owner acceptance is claimed.

## Regression and validation boundary

New app tests cover full positive/negative axis amplitude, diagonal magnitude, stopping at the target, and readiness rejection for fresh quiet/legal/dense sessions. Restoring the old 1,000 helper fails the amplitude/magnitude regression. Removing the setup guard's throw fails the expected-error regression. Passing readiness is also checked not to throw.

Validated locally:

- The corrected scratch setups compile and reach the conditions above on Swift 6.2 Linux.
- `swiftc -frontend -parse` accepts the full edited app-test file.
- `git diff --check` passes.
- API names and types match `GameSession`, `ProbePilot`, `PlayerCommand`, `EncounterRuntime`, and `PresentationSnapshot`; the autopilot package dependency already exists.

Still required on macOS: app-target typechecking, execution of the two new regression tests and whole-scene export test, fresh native/half/grayscale/deuteranopia/overlay/SE plates, and actual crop/occlusion review. Linux syntax parsing is not an iOS build or macro-expansion/typechecking proof. Previously retained plates/manifests are historical artifacts, not proof this repaired exporter ran successfully. The scratch core-suite baseline remains 889 tests with the separately documented receipt timestamp tie-break failure, not an all-green claim.

No commits or pushes were made by this lane. Source-art registration and the final integration commit belong to the coordinating session.
