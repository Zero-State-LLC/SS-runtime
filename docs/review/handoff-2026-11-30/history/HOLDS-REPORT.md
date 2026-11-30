# Native held-route follow-up

Requested by coordinator 2026-11-29. Uses the same current-core executable and exact tick1500 digest guard as MOTION-REPORT.md. No source, test, fixture, runtime, or baseline edits. All commands are ordinary `Simulation.step` movement or neutral input. Continuation Y is always 576.27734375.

| Rate | Leg durations (-X, neutral, +X, neutral, -X) | X endpoints | Final tick | Final integrity |
|---|---|---|---|---|
| 32767 | 30,20,37,20,37 | 778.5390625,778.5390625,926.5390625,926.5390625,778.5390625 | 1644 | 149 |
| 16384 | 60,20,74,20,74 | 778.5390625,778.5390625,926.5390625,926.5390625,778.5390625 | 1748 | 147 |

Full final digest: `86a53db080dded44bd1d089c4c7f5763fd21b136bf5757aab0916554ff35ee86`.
Half final digest: `6a050ea7b5fd907ed58eaf91b7107a070b62d664c62371a0a1ff6a0a0d2789e6`.

Both nominal routes were reproduced twice with byte-identical command/state JSONL. All 392 continuation ticks remain playing, have no upgrade pending, no solid blockers, and exact actual-versus-intended displacements. Neutral legs actually remain stationary. These routes take normal damage: **do not assert integrity150**. Initial validation reused the earlier routes' damage-free assumption and failed honestly. The held-route validator instead checks the requested survival contract and records the actual minimum integrity. No product assertion or fixture was changed.

Conservative two-extra-tick callback variant, including two extra neutral ticks:

| Rate | Leg durations | X bounds | Final tick | Integrity | Digest |
|---|---|---|---|---|---|
| 32767 | 32,22,41,22,41 | 770.5390625..934.5390625 | 1658 | 149 | `0c6796638317d6a69ef94a2af8677f605828481e7139f9e3c9a4e8e05349a2f3` |
| 16384 | 62,22,78,22,78 | 774.5390625..930.5390625 | 1762 | 147 | `ffa67b46d690fde5caa23c8220d7318c6c8c2c1532fa98dc9fa42982aac50e66` |

Each overshoot variant was run once. Both are unblocked, playing, and have exact intended deltas. These are measured conservative example trajectories, not exhaustive proof of every callback interleaving. No collision evidence requires narrowing thresholds from780/925 to818/898.

Run one nominal route: `./run.sh 32767 -1,0,30 0,0,20 1,0,37 0,0,20 -1,0,37` or `./run.sh 16384 -1,0,60 0,0,20 1,0,74 0,0,20 -1,0,74`.

Evidence: `full-holds-{trace,repeat}.jsonl`, `half-holds-{trace,repeat}.jsonl`, `full-holds-overshoot.jsonl`, `half-holds-overshoot.jsonl`. `python3 validate-holds.py` checks all four trajectories and emits `validation-holds.json` with per-leg digests. Existing test failure is tracked by #278 per coordinator. The full suite was not rerun for this follow-up.
