# Whole-scene capture coverage escalation

Filed **Zero-State-LLC/SS-runtime#279**, `Defect: whole-scene exporter passes after legal encounter predicate times out`.
Issue: https://github.com/Zero-State-LLC/SS-runtime/issues/279
Full factual report: `/home/myslef/.jcode/scratch/ss-scene-coverage-issue-body.md`.

## Verified evidence
- Exact source inspected through GitHub contents API at `7ddb43207161905c57a80b07636fd2fd8c8859d7`, not the older `/home/myslef/ss-game-audit/SS-runtime` checkout.
- Run `46233360482`, Release job `141253886244` succeeded. Release artifact `15298929517` belongs to that exact commit and has archive digest `sha256:b7e512a46807ba4960a8ebe6b52e20d8352992c448cc5865179973289bc4b3a1`.
- `environment-head/xcodebuild.log:2300` records the whole-scene test passing in 14.019 seconds, with `TEST SUCCEEDED` at line 2320.
- Legal capture manifest records tick 700, 3 snapshot enemies, 0 projectiles. Actual native PNG shows HIDDEN / QUIET corridor composition. Source exits its bounded legal setup loop into export unconditionally without verifying the encounter predicate.
- Dense PNG visually inspected: enemies cluster at the upper edge, with bodies clipped by the image edge and obscured by HUD. `enemiesVisible: 11` is `snap.enemies.count`, not a visible-on-screen count. Mines and projectiles use the same snapshot-count naming pattern.
- The legal session is reused for both SE-handedness plates.

## Duplicate check and limitations
Reviewed issue inventory and bodies of #240, #242, #266. #240 is a separate older existing-art harness camera-crop issue, with corrected staged framing reported. #242 is gallery publication parity. #266/#133 are umbrella delivery work. New focused #279 links those distinctions.
No collision, steering, camera, or simulation root cause is claimed proven. This is an artifact/source coverage diagnosis, not a new local iOS execution. The agent host is Linux. The overall CI run was not represented as green while Debug was pending.
No repository files, tests, fixtures, or simulation were modified. No commit required. Earlier lane's unchanged full Swift test run remains documented in `ss-receipt-defect.md`.

Evidence directory: `/home/myslef/.jcode/scratch/ss-visual-verification/environment-head/`.
Artifact expires 2026-12-06T06:39:01Z. Local retained artifacts and report preserve the inspected evidence.
