# Surveillance Survivor Runtime — Architecture & Ownership Guide

## 1. Architectural Overview

Surveillance Survivor Runtime separates **deterministic 60 Hz gameplay authority** from **iPhone presentation, audio, input, and persistence**:

1. **`SurveillanceCore` (`Sources/SurveillanceCore/`)** — Platform-independent Swift 6 library with zero UIKit, SwiftUI, SpriteKit, AVFoundation, CoreHaptics, OSLog, wall-clock, or unseeded RNG dependencies:
   - `Determinism/` & `Geometry/`: Fixed-point `Q8`, 128-bit integer math, CORDIC trig, `SplitMix64` + `Xoshiro256StarStar`, `EntityID`, `CanonicalJSON`, `SHA256`, `AABB`/`Circle` swept collision & LOS.
   - `Contracts/`: Fail-closed loaders for pinned `SS-specs` contracts (`CombatContent`, `ArenaManifest`, `AssetCatalog`, `ReplayEnvelope`, `ReplayMatrix`, `RuntimeBundleFilter`, `GateRegistry`) and `JSONScalar`.
   - Domain & `World/`: `Player`, `Exposure`, `Combat` (`CombatFeedbackFrame`), `Camera`, `Arena` (`RulesViewport`), `Enemies`, `Events` (`PresentationReceiptMetadata`), and `World` (`Simulation`, `WorldState`, `TutorialState`, `LethalWarning`).
   - `Presentation/`: Pure value-type projectors (`PresentationSnapshot`, `AudioProjector`, `HUDLayout`, `ProceduralVFX`, `ClipMetadata`, `TelegraphProjection`, `Medals`, `GhostRun`, `DailyRun`).
   - `Acceptance/` & `Telemetry/`: `ReceiptArchive` (`run-receipt-002`), `D021Ceilings`, `PeakDensityProfiler`, `ReleaseCandidateEvidence`.
2. **`SurveillanceAutopilot` (`Sources/SurveillanceAutopilot/`)** — Heuristic bot pilot (`ProbePilot`) consuming only public `SurveillanceCore` APIs, shared cleanly by `SurveillanceCoreTests` (`PacingProbe`, `DeviceSittingQA`) and `SSRuntime` (`DebugAutopilot` in Debug/Test builds).
3. **`SSRuntime` (`App/`)** — iPhone application target (`iOS 18.0+`, XcodeGen `project.yml`):
   - `GameSession.swift`: Headless framework-free session coordinator stepping `Simulation` and its presentation projectors without SpriteKit/UIKit or `@MainActor` coupling (enabling pure headless test execution).
   - `GameScene.swift`: Fixed-step display-link accumulator, multi-touch routing (`TouchController`), pause/interruption coordination, ghost playback, and renderer orchestration.
   - Renderers & Audio: `WorldRenderer` (permanent 2.5D `+45° / 0.5 Y` scene graph), `HUDRenderer`, `VFXRenderer`, `BossCourtRenderer`, `CombatFeedbackRenderer`, `FeelPassLayers`, `LockdownTintLayer`, `TextureResolver`, `AudioEngine` (`EffectVoicePool` + 8 `PitchedVoice` channels).
   - SwiftUI Shell & Persistence: `SSRuntimeApp`, `GameContainerView`, `TitleView`, `PauseOverlayView`, `SettingsView`, `UpgradeSelectionView`, `TerminalAccessibilityOverlay`, and injectable `AppStorage`-backed stores (`SettingsStore`, `GhostStore`, `MedalStore`, `ReceiptStore`, `ReleaseEvidenceStore`).

## 2. Dependency Rules (Machine-Enforced by `scripts/test_architecture_governance.py`)

- `Sources/SurveillanceCore/` MUST NOT import `UIKit`, `SwiftUI`, `SpriteKit`, `AVFoundation`, `CoreHaptics`, or `OSLog`, and MUST NOT invoke `.random(`, `SystemRandomNumberGenerator`, `UUID()`, `ProcessInfo`, `DispatchQueue`, or `Task.sleep`.
- `Sources/SurveillanceCore/{Determinism,Geometry,Player,Exposure,Combat}/` MUST NOT reference types defined in `Sources/SurveillanceCore/Presentation/` or `Acceptance/`.
- `App/GameSession.swift` MUST NOT import `SpriteKit` or `UIKit`.
- `project.yml` MUST NOT compile source files directly from `Tests/`.
- `App/BenchmarkReviewArt.swift` MUST remain gated behind `#if DEBUG || SS_RENDERER_TEST_SUPPORT` so review fixtures never ship in `Release` binaries.
- `SPEC_PIN.txt`, `SPEC_BASELINE.md`, `ContractVersions.swift`, `README.md`, and `asset-catalog-001.json` MUST agree on the pinned `SS-specs` commit and active contract identities.

## 3. Architecture Decision Records

- [ADR-001: Single Source of Truth for Elite and Boss Combat Parameters](ADR-001-combat-content-single-source-of-truth.md)
- [ADR-002: App Shell Lifecycle, Intro Interruption Safety, and Non-Advancing Frame Governance](ADR-002-shell-lifecycle-and-interruption-authority.md)
- [ADR-003: Injectable Application Support Storage and Deterministic Receipt Archive Ordering](ADR-003-injectable-persistence-and-deterministic-archive.md)
- [ADR-004: SurveillanceAutopilot Target Extraction and Cohesive Simulation / GameSession Decomposition](ADR-004-autopilot-target-and-simulation-decomposition.md)
- [ADR-005: Inverting Upward Core-to-Presentation and Determinism-to-Camera Dependencies](ADR-005-domain-presentation-dependency-inversion.md)
- [ADR-006: Machine-Enforceable Architecture Governance Gates in CI](ADR-006-enforceable-architecture-ci-gates.md)

## 4. Resolved Architecture & Packaging Decisions (`PD-001`–`PD-004`)

- **PD-001 (`RESOLVED` — Player-Facing Upgrade Copy):** `UpgradePresentation.swift` matches `upgrades-003` (`D-113`, `D-115`), explicitly stating Signal Jammer's M-A/M-B heat reinforcement cancellation and Ricochet Pulse's enemy-kill-or-camera-hit chain condition across visual cards and VoiceOver labels.
- **PD-002 (`RESOLVED` — Terminal Return-to-Title Action):** Per `run-shell-001` (`D-126`), `TITLE` lives exclusively on `PauseOverlayView` (§8.1) so the `460 × 262` terminal card preserves centered `RESTART` and `>= 44 × 44 pt` touch targets on the `667 × 375` SE safe canvas without clutter.
- **PD-003 (`RESOLVED` — App Bundle PNG Deduplication):** Retired `D-126` orphan PNGs are purged from `Resources/RuntimeAssets` (enforced by `RuntimeBundleTests`), and `project.yml` strips `RuntimeAssets/*.png` in shipping non-testable `Release` builds (`ENABLE_TESTABILITY != YES`) where all sprites resolve from `Assets.car` `.spriteatlas` bundles, reclaiming `29.25 MiB` while keeping `.m4a` audio and all SwiftPM/Simulator test targets intact.
- **PD-004 (`DEFERRED` — AI Range Authoring):** Remaining prose-specified range/dash constants (`210`, `240`, `288`, `72`) are deduplicated to single Swift authorities under `ADR-001` and deferred to the next intentional `combat-content` version bump to avoid gratuitous `WorldState.digest()` golden churn.
