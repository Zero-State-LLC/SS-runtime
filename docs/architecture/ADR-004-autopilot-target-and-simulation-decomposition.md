# ADR-004: SurveillanceAutopilot Target Extraction and Cohesive Simulation / GameSession Decomposition

- **Status:** Accepted (2026-11-28)
- **Context & Observed Problem:** (1) `project.yml:38` compiled `Tests/SurveillanceCoreTests/PacingProbe/ProbePilot.swift` (1,002 LOC) directly from `Tests/` into the `SSRuntime` application target; (2) `World/Simulation.swift` grew to 2,129 LOC combining tick orchestration, combat/projectiles, encounters/gates, objectives/extraction, and 542 LOC of `testing_*` scenario builders; (3) `App/GameScene.swift` (1,421 LOC) combined the pure `@MainActor GameSession` model with SpriteKit/UIKit `GameScene` view code, while `App/BenchmarkReviewArt.swift` compiled into shipping `Release` binaries.
- **Existing Constraints:** `ProbePilot` is required by `SurveillanceCoreTests` (`swift test` Debug + Release) and by `SSRuntime` `#if DEBUG` autopilot + `BenchmarkCaptureTests`; `SSRuntimeTests` runs in both `Debug` and `Release` CI matrix legs with `SS_RENDERER_TEST_SUPPORT`.
- **Alternatives Considered:**
  1. Move `ProbePilot` into `SurveillanceCore`. (Rejected: bloats shipping `Release` `SurveillanceCore` binary with 1,002 LOC of test/QA bot heuristics.)
  2. Define a dedicated `SurveillanceAutopilot` SwiftPM library target (`Sources/SurveillanceAutopilot/ProbePilot.swift`) depending only on public `SurveillanceCore`, linked by `SurveillanceCoreTests` and `SSRuntime`; split `Simulation.swift` into domain extension files (`+Combat`, `+Encounters`, `+Objectives`, `+ScenarioHooks`); extract `App/GameSession.swift`; gate `BenchmarkReviewArt` with `#if DEBUG || SS_RENDERER_TEST_SUPPORT`. (Selected: clean target graph, zero Release bloat.)
- **Implications:** Eliminates `App -> Tests/` dependency inversion, shrinks `Simulation.swift` and `GameScene.swift` into focused bounded modules, and strips benchmark review code from Release archives.
- **Verification Requirements:** `CI/swift`, `CI/device-sitting`, `CI/app (Debug)`, and `CI/app (Release)`.
- **Revisit Conditions:** If XcodeGen is replaced by pure SwiftPM iOS app targets in a future Xcode baseline.
