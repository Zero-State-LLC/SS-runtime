# ADR-005: Inverting Upward Core-to-Presentation and Determinism-to-Camera Dependencies

- **Status:** Accepted (2026-11-28)
- **Context & Observed Problem:** `Determinism/Xoshiro256StarStar.swift` called upward into `Camera/CameraPlacement.placementSeed`, while core domain files (`WorldState`, `Simulation`, `ArenaReachability`, `CivicSeamIdentity`, `SpawnFairness`, `CameraDestructionReceipt`) depended upward on types placed inside `Presentation/HUDLayout.swift` (`Handedness`, `RulesViewport`, `PresentationCamera`, `TutorialStep`, `TutorialState`, `cameraObjectiveTotal`). `Simulation.step` also ran `ExposureState.resolveTick` twice per tick when `signalJammer` was active just to derive `signalJammerSuppressedPulse`.
- **Existing Constraints:** Public type names and signatures in `SurveillanceCore` must remain source-compatible across `App/` and `Tests/`.
- **Alternatives Considered:**
  1. Split `SurveillanceCore` into multiple SwiftPM modules (`SurveillanceMath`, `SurveillanceSim`, `SurveillancePresentation`). (Rejected: high churn across `@testable import SurveillanceCore` in 109 test files for minimal gain once intra-package boundaries are machine-enforced.)
  2. Relocate domain types (`Handedness`, `RulesViewport`, `PresentationCamera`, `TutorialState`) into `Determinism/` / `Arena/` / `World/`, return `suppressedPulseExposure` directly from `ExposureState.resolveTick`, and enforce layer import rules via `scripts/test_architecture_governance.py`. (Selected: zero API breakage, clean unidirectional DAG.)
- **Implications:** `Determinism/`, `Geometry/`, `Player/`, `Exposure/`, and `Combat/` become strictly downward-free of `Presentation/` dependencies, and `ExposureState.resolveTick` runs once per tick.
- **Verification Requirements:** Full `SurveillanceCoreTests` suite + `scripts/test_architecture_governance.py` layer dependency check.
- **Revisit Conditions:** If `SurveillanceCore` grows beyond ~35k LOC and multi-target incremental build times warrant physical target splitting.
