# ADR-002: App Shell Lifecycle, Intro Interruption Safety, and Non-Advancing Frame Governance

- **Status:** Accepted (2026-11-28)
- **Context & Observed Problem:** `GameContainerView` and `GameScene` exhibited three lifecycle defects: (1) if `scenePhase` transitioned to `.inactive` during the 120-frame `IntroSequence` (while `pausesOnInterruption == false` per `RS-028`), finishing the intro immediately started authoritative 60 Hz gameplay ticks while the app remained `.inactive`; (2) `FrameTimeCollector.recordFrame` ran before `guard !runPaused else { return }`, contaminating Gate C gameplay percentiles with paused/Title/Settings frames; and (3) `GameScene.update(_:)` executed `stepAuthoritativeTick()` at 60 Hz on static `.upgradeSelectionPending` and terminal screens, invalidating `cachedSnapshot` and rebuilding presentation state 60 times/second.
- **Existing Constraints:** Must preserve `RS-028` (`pausesOnInterruption == false` during intro) and `scripts/test_runtime_audit_guards.py` pause/audio wiring invariants.
- **Alternatives Considered:**
  1. Unmount `SpriteView` whenever `!started || showPause`. (Rejected: destroys GPU texture caches and breaks `GameScene` continuity across pause/resume.)
  2. Track `sceneIsActive: Bool` on `GameScene`, auto-pause on intro completion when `!sceneIsActive`, gate `FrameTimeCollector` behind `!runPaused`, skip idle `stepAuthoritativeTick()` on terminal / unselected upgrade boundaries, and hide unstarted `SpriteView` accessibility/hit-testing under `TitleView`. (Selected: minimal complexity, zero GPU teardown.)
- **Implications:** Eliminates background simulation advance after intro interruption, removes idle CPU/allocation churn on Upgrade and Terminal cards, and isolates Gate C frame-time measurements to active play.
- **Verification Requirements:** `InterruptionTests`, `DevicePresentationRegressionTests`, `WeaponUpgradePresentationTests`, and new `PersistenceLifecycleTests`.
- **Revisit Conditions:** If `SS-specs` revises `RS-028` to pause immediately during the intro sequence itself.
