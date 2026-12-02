# Camera-space enemy one-shot facing repair

## Authority and scope

BP-003, T1044/T1045, pinned SS-specs `5d559319fc54ff5d42b468c2f1ab40cf5a23e38c`, `animation-timing-migration.md:49-55` requires event-tick enemy presentation-facing for one-shot hurt, commit and defeat clips, with unchanged live-state fallback. This is presentation plumbing, not gameplay or art admission.

## Defect and repair

The Stage 1 `GameSession` projects live enemy directions into camera space, but `ReactionClipTracker.ingest` used world-axis direction in four enemy event paths. A world vector `(10,10)` therefore produced live facing `n` while its hurt, defeat and held commit selected `e`. Player reactions already received projected facing.

Add a nonescaping direction selector with the original world-axis mapping as default. GameSession supplies camera-space projection only when its existing `use25DCameraSpaceFacing` switch is enabled. All four enemy occurrence paths use that selector once when creating the occurrence. Stored direction and start tick remain stable across subsequent turns. No authoritative movement, clip duration, cancellation, fallback or digest changes.

## Verification

On November 30, 2026, `swift test --filter CameraSpaceReactionTests` compiled successfully and failed with 12 expected assertions before the four mappings were replaced. It covers all four projected quadrants for hurt, later turns and new events, removed-enemy defeat, three transition-commit roles, and contact commit without changing player-facing behavior.

Post-repair command: `swift test --filter 'CameraSpaceReactionTests|ReactionClipTrackerTests|CommitClipTests'` passed all 23 tests on November 30, 2026. Full native `swift test` passed: 893 tests in 132 suites, exit 0 (803.320 seconds of tests; November 30, 2026). Log: `$JCODE_SCRATCH_DIR/ss-convergence-evidence/facing-full.log`. This run covers the camera-space repair branch, not the combined receipt/source-binding integration branch. Unit checks are not native-scale visual acceptance.

Native integration caught a Swift 6.3.2 app-target compiler diagnostic failure on the ternary of static function references. The app wiring now uses an explicit closure with the same selector behavior. Native test execution then reached the same CoreSimulator launch hang as the unchanged baseline, including after rebooting the task-created simulator. Both process samples retain the `host_support_mig_launch_app` wait. Renderer execution is blocked, not passed. A separate Debug build-only check on the combined integration branch completed with `BUILD SUCCEEDED` (exit 0, November 30, 2026), proving app compilation without implying simulator acceptance.
