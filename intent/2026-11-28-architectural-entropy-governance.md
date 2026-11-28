# Intent — Architectural Entropy Reduction and Engineering Governance

Author: Daniel Meyer / Antigravity
Date: 2026-11-28
Status: accepted
Product: Surveillance Survivor Runtime (`Zero-State-LLC/SS-runtime`)

This file is a runtime-only proto-spec (`intent/README.md`).
It governs internal architectural decoupling, fail-closed validation, lifecycle safety, deduplication, and automated CI architecture guards without altering gameplay rules or pinned `SS-specs` contracts.

## Problem / why now

Rapid vertical-slice iteration through Stage 1 (`visual-language-002`, `clip-metadata-002`, 2.5D renderer) and Stage 2 (`ss-rules-015`, `D-127`) accumulated measurable architectural entropy across `Sources/SurveillanceCore`, `App/`, `project.yml`, and `scripts/`:

- `RunTelemetrySnapshot.swift:76` and `RunInstrumentation.swift:153` treat `.upgradeSelectionPending` as terminal (`state.outcome != .playing`) `[verified: Sources/SurveillanceCore/Telemetry/RunTelemetrySnapshot.swift#L76, App/Instrumentation/RunInstrumentation.swift#L153]`.
- `GameContainerView` + `GameScene` allow simulation ticks to start if `scenePhase` became `.inactive` during the 2-second `IntroSequence`, record paused/Title frames into Gate C `FrameTimeCollector`, and run 60 Hz no-op authoritative steps on static Upgrade and Terminal screens `[verified: App/GameContainerView.swift#L83-L87, App/GameScene.swift#L747-L787]`.
- `MedalStore.record` reports unpersisted medals as `NEW` when disk writes fail, and file-backed stores (`GhostStore`, `MedalStore`, `ReceiptStore`, `ReleaseEvidenceStore`) hardcode `Application Support` without directory injection `[verified: App/MedalStore.swift#L42-L54]`.
- `CombatContent.swift` ignores `elite.cycle`, `boss.phases`, and `boss.attacks` in `combat-content-010.json`, duplicating those numbers across up to 4 Swift files (`BossSystem`, `EnemySystem`, `TelegraphProjection`, `LethalWarning`), and omits per-archetype ability checks needed to prevent runtime force-unwrap traps `[verified: Sources/SurveillanceCore/Contracts/CombatContent.swift#L324-L456, Sources/SurveillanceCore/Enemies/EnemySystem.swift#L167-L264]`.
- `project.yml:38` compiles `Tests/SurveillanceCoreTests/PacingProbe/ProbePilot.swift` across target boundaries into `SSRuntime`, while `Simulation.swift` (2,129 LOC) and `GameScene.swift` (1,421 LOC) mix distinct responsibilities and upward `Domain -> Presentation` dependencies `[verified: project.yml#L38, Sources/SurveillanceCore/World/Simulation.swift, App/GameScene.swift]`.

## Proposed outcome

Observable done (verifiable via local Python guards and the full 5-job macOS CI matrix):

- Zero authoritative gameplay, contract byte-parity, or golden SHA-256 digest changes (`ss-rules-015` replays, complete-run vectors, and `DeviceSittingQA` remain bit-for-bit identical).
- Single source of truth for `RunOutcome.isTerminal`, `CombatContent` elite/boss parameters, `JSONScalar` strict non-boolean numeric parsing, `SPEC_PIN.txt` CI checks, and `AppStorage` directory resolution.
- Clean module and target boundaries (`SurveillanceAutopilot` SwiftPM target, `GameSession.swift` decoupled from `SpriteKit`/`UIKit`, `Simulation+*.swift` subsystem extensions, domain types moved out of `Presentation/HUDLayout.swift`, `BenchmarkReviewArt` gated out of `Release`).
- Machine-enforceable architecture test suite (`scripts/test_architecture_governance.py`) running in `.github/workflows/ci.yml` (`spec-parity` job).

## Affected users / systems

- Users: Contributors, human developers, and concurrent AI coding agents; iPhone players benefit from fixed background-intro pause safety, accurate medal persistence reporting, and eliminated 60 Hz idle/allocation hot spots.
- Systems: `Sources/SurveillanceCore/`, `Sources/SurveillanceAutopilot/`, `App/`, `AppTests/`, `Tests/SurveillanceCoreTests/`, `project.yml`, `Package.swift`, `scripts/`, `.github/workflows/ci.yml`, `docs/architecture/`.

## Constraints

Product-true locks (do not reopen in implement):

- Spec-pinned runtime (`SS-specs@13b758a1869977385038e0c7feeafeb3a1f4d4a7`). Do not invent gameplay the pinned `SS-specs` commit does not name.
- Preserve all 5 `scripts/test_runtime_audit_guards.py` contracts, `scripts/spec_parity.sh`, `scripts/test_run_receipt_schema.py`, `SurveillanceCoreTests`, `SSRuntimeTests` (Debug + Release), and `DeviceSittingQA`.
- Reuse existing `.github/workflows/ci.yml` without adding new GitHub Actions workflow files (`SS-specs/AGENTS.md` §GitHub Actions).

Non-goals:

- Another level, weapon, character, campaign system, online feature, or meta-progression.
- Unapproved changes to player-facing copy, gameplay balance, or `SS-specs` schemas/contracts.

## Open questions

- Resolved in `docs/architecture/ARCHITECTURE.md` §4 (`PD-001`..`PD-004`, owner approved 2026-11-28).

## Claims

| Claim | Label |
|---|---|
| `RunTelemetrySnapshot` and `RunInstrumentation` misclassify `.upgradeSelectionPending` as terminal | `[verified: Sources/SurveillanceCore/Telemetry/RunTelemetrySnapshot.swift#L76, App/Instrumentation/RunInstrumentation.swift#L153]` |
| `combat-content-010.json` already contains exact `elite.cycle`, `boss.phases`, and `boss.attacks` values matching hardcoded Swift constants | `[verified: Sources/SurveillanceCore/Resources/contracts/combat-content-010.json#L206-L380]` |
| `ProbePilot.swift` imports only public `Foundation` and `SurveillanceCore` APIs | `[verified: Tests/SurveillanceCoreTests/PacingProbe/ProbePilot.swift#L1-L2]` |
| `scripts/admit_environment_art.py` and sibling scripts reference deleted pre-Stage-2 contract filenames | `[verified: scripts/admit_environment_art.py#L44-L63]` |

## Next

Implement in cohesive, independently committed and verified batches on `feat/arch-governance`, recorded in `docs/architecture/ADR-001`..`ADR-006` and validated across the full CI matrix.
