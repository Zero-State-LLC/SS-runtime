# D-134 mine warning reconciliation

Authority: SS-specs PR122, `ec9b35e3b8c9f8a7e61ae42a9c8351850a345589`, accepted owner decision November 30, 2026. Runtime ticket #294, T1063. This is a dependent candidate, not merged adoption.

## Behavior and scope

Only armed-mine warning containment changes: Player center must be within `mine.radius`, inclusive, just as actual mine damage already requires. Imminent arming remains the existing one-tick predicate. Scaled lethality, lifetime filtering, other warnings, actual damage, collision and replay authority are untouched.

The regression exercises the real `LethalWarning.isOn` and `Simulation.step` interfaces at distances 41, 42, 43, 55, 56 and 57 with radius 42 for armed and one-tick-from-arming mines. It checks warning, next-tick Integrity and damage event together. Existing independent-threat, scaled damage and digest-isolation tests remain.

## Observed checks

- Before implementation: `swift test --filter LethalWarningTests` failed only the new armed boundary case at distances 43, 55, 56 and 57 (four issues). Saved `d134-mine-red.log` under the local evidence scratch directory.
- Minimal implementation: same focused suite passed all 16 tests, including both parameter cases (`d134-mine-green.log`).
- Added actual next-tick damage correlation: all 16 tests passed (`d134-mine-damage.log`).
- `bash scripts/spec_parity.sh` fetched exact published authority and passed every bundled contract and fixture, with only the already documented catalog pin-field normalization.
- Legal-route validator: 33 tests passed normally and 33 with Python optimization after synchronizing the current pin. Historic packets retain their old validation-tool revision and are not silently relabeled.
- Full `swift test`: 901 tests in 133 suites passed in 612.078 seconds on November 30, 2026 (`d134-full-swift.log`). Native renderer checks are tracked separately. No human acceptance or physical performance result is claimed here.

No approved image, geometry, placement, contract content, golden replay fixture or damage implementation changed. The specification dependency stack and independent runtime review remain required before merge.
