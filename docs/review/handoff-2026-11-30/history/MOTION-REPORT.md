# Ordinary-command motion continuation evidence

## Provenance and scope

- Runtime source: `b423a8f19821ce0f2cd733931c61eb6128744fae`, branch `feat/environment-fidelity-pipeline`.
- Pinned spec: `5d559319fc54ff5d42b468c2f1ab40cf5a23e38c`, ruleset `ss-rules-015`, arena `civic-seam-arena-005`.
- This directory is an independent copy of `/home/myslef/.jcode/scratch/ss-legal-route-probe`. Current `Sources/SurveillanceCore` and `Sources/SurveillanceAutopilot` were copied over and byte-compared to runtime. The existing baseline and tracked runtime files were not changed.
- Only `Simulation.make(seed: 1)` and `Simulation.step(command:)` mutate authority. No `@testable`, testing hooks, position/integrity resets, teleports, core edits, or fixture changes in the probe.
- `ProbePilot(.competent)` supplies ordinary input for ticks 1...1500. Every setup command is in each JSONL trace. Then the probe requires digest `0da84d57869cf45436ba06cff8656d30c790e94ac67c8daf1e946c7935136bfe`, position `(898.5390625,576.27734375)`, integrity 150, and no active dodge before continuation.

## Reproduce

From this directory: `bash reproduce-motion.sh`. This compiles with the existing local `swift:6.2-noble` Docker image, executes four routes twice, and writes `validation-motion.json`. Alternatively `./run.sh RATE DX,DY,TICKS ...` runs one custom route. The concrete driver is `Sources/ReplayProbe/main.swift`.

All continuation commands have `moveY=0`, `dodgePressed=false`, no upgrade selection. Rate 32767 means exactly 4 world units per tick, rate 16384 quantizes to exactly 2. Fixed simulation rate is 60 Hz. Negative world X is not necessarily screen-left joystick input.

## Recommended depth reversal

| Rate | Commands after tick1500 | Duration | Final tick |
|---|---|---|---|
| Full | `(-32767,0)` x20, `(32767,0)` x20, `(-32767,0)` x20 | 60 ticks / 1 s | 1560 |
| Half | `(-16384,0)` x40, `(16384,0)` x40, `(-16384,0)` x40 | 120 ticks / 2 s | 1620 |

Both routes: X bounds `[818.5390625,898.5390625]`, Y constant `576.27734375`. Endpoints X `818.5390625 -> 898.5390625 -> 818.5390625`. All ticks remain playing, integrity 150. Actual deltas equal commanded displacements, with zero blocked ticks and no intended-position solid penetrations.

For parklet arena root `(869,555)`, front depth is clear at `x+y <= 1424`, equivalently `x <= 847.72265625` on this row. Full route depth-clear/behind/clear transitions occur at ticks **1513, 1528, 1553**. Half transitions occur at **1526, 1555, 1606**. The sequence begins behind the root, moves clear, reverses behind, and clears again. Depth ordering is not by itself rendered overlap.

## Optional side-exit route

| Rate | Commands after tick1500 | Duration | Final tick |
|---|---|---|---|
| Full | `(-32767,0)` x20, `(32767,0)` x70 | 90 ticks / 1.5 s | 1590 |
| Half | `(-16384,0)` x40, `(16384,0)` x140 | 180 ticks / 3 s | 1680 |

Both endpoints: `(1098.5390625,576.27734375)`. Bounds X `[818.5390625,1098.5390625]`. Both remain playing at integrity150 and have zero blocked deltas. This supplies a candidate lateral exit after reversal, not a claim of pixel-mask clearance. The row lies below the solid starting at `(1008,656)` with more than the 18-unit body radius of vertical clearance, so moving right toward X1098 does not hit it.

## Evidence and limits

- `full-depth-{trace,repeat}.jsonl`, `half-depth-{trace,repeat}.jsonl`, `full-side-{trace,repeat}.jsonl`, `half-side-{trace,repeat}.jsonl` are independently replayed, byte-identical pairs.
- `validation-motion.json` contains exact bounds, transition ticks, terminal states, leg digests and SHA256 trace hashes. `validate-motion.py` checks all 450 continuation ticks across the four distinct routes.
- Root/depth annotations do not certify sprite overlap, actual opacity transitions, frame lifecycle, or visual acceptance. No SpriteKit execution occurs on Linux. Coordinator must cross-check these ordinary trajectories in the renderer.
- Multiple simultaneous occluders are not established by this bounded parklet route. No claims of that coverage or broader gameplay acceptance are made.
- Unchanged `swift test` finished **exit 1: 889 tests in 131 suites, one issue** in the isolated package. It reports a failure in `sameTimestampReceiptsFormatUTCAndTieBreakByCanonicalUTF8Filename` at `ReceiptArchiveCompatibilityTests.swift:130`, actual order `[run-same-z.json,run-same-B.json,run-same-a.json]`, expected `[run-same-B.json,run-same-a.json,run-same-z.json]`. Tests byte-match current runtime. No assertion/fixture/CI changes were made. `current-swift-test.log` preserves evidence. Defect escalation was sent to the coordinator because issue-tracker actions are outside this scratch-only/no-credentials lane.
