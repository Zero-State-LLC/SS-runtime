# Production convergence ledger

Snapshot: 2026-11-30 UTC. This is engineering evidence, not merge, visual, or release acceptance.

## OBSERVED authority and dependency graph

Live GitHub metadata and fetched refs establish:

- SS-runtime main: `d56a76c19b783f07dd8dd32c6e78ad106fb8feac`.
- SS-specs main: `983a4ca3427bd8a9d30056bccf356fe0f715312e`.
- Integrated runtime branch / PR277: `0668465d016f5b15f3d7be87e37967d437cd9586`.
- Its exact specification pin / PR118: `5d559319fc54ff5d42b468c2f1ab40cf5a23e38c`.
- Main and integrated branches are distinct authority states. The latter is not main adoption.

```mermaid
flowchart LR
  S115[Specs115 receipts] --> S116[Specs116 Stage1]
  S116 --> S117[Specs117 Stage2]
  S117 --> S118[Specs118 controlled art]
  R235[Runtime235 receipts] --> R263[Runtime263 Stage1]
  R263 --> R264[Runtime264 Stage2]
  R264 --> R265[Runtime265 architecture]
  R265 --> R273[Runtime273 Player]
  R273 --> R274[Runtime274 Cameras]
  R274 --> R275[Runtime275 enemies]
  R275 --> R276[Runtime276 elite and boss]
  R276 --> R277[Runtime277 environment]
  S115 -. authority .-> R235
  S116 -. authority .-> R263
  S117 -. authority .-> R264
  S117 -. authority .-> R265
  S118 -. authority .-> R273
  S118 -. authority .-> R274
  S118 -. authority .-> R275
  S118 -. authority .-> R276
  S118 -. authority .-> R277
```

The arrows follow actual PR bases, not PR numbering. Specs92 (Vendor ring) and specs63 (audio masters) separately target main. Specs92 currently has merge conflicts. Do not sweep either into the stack without checking retained semantics and owner decisions.

| PR | Exact head | Actual base |
|---|---|---|
| specs115 | dc4c7ccc02294dd8c916ee59a0cf44dd1ad64311 | main |
| specs116 | 0e0290eda4eb66792cf215f4ba52f0f95ebbd357 | intent/receipt-contract-reconciliation-20261115 |
| specs117 | fdbfa65a90cb02c7ffe0945898589c851b93856a | feat/stage1-civic-seam-25d-specs |
| specs118 | 5d559319fc54ff5d42b468c2f1ab40cf5a23e38c | feat/stage2-rules-015-specs |
| runtime235 | 0132c250f78180aa74802f9a243ad559022aaf39 | main |
| runtime263 | ecac7b86a52d759cf40cbdae5ad1984da2e6864d | fix/receipt-v2-contract |
| runtime264 | 76a79da7021d46a5ca9ac0aab3b0964878518903 | feat/stage1-civic-seam-25d-runtime |
| runtime265 | ab3747f4b942c4b33acfffc09ac897e1c36dbbc3 | feat/stage2-rules-015-runtime |
| runtime273 | 9bb2b877340399e6f5c222e001397bc01ab3eb68 | feat/arch-governance |
| runtime274 | 959b4b92acbf79641f90ba1efde6eb2389808441 | feat/player-source-pipeline |
| runtime275 | bfa87cf6331ad942bca299df4d7e6ed1627e8680 | feat/camera-source-pipeline |
| runtime276 | e9df0bbb288424851a3058c1fb13cb6ce7cabe63 | feat/enemies-standard-pipeline |
| runtime277 | 0668465d016f5b15f3d7be87e37967d437cd9586 | feat/elite-boss-pipeline |

The integrated identities are `ss-rules-015`, `civic-seam-content-010`, `civic-seam-arena-005`, `runtime-kernel-001`, `run-receipt-002`, `clip-metadata-002`, `visual-language-002`, `presentation-assets-004`, `arena-presentation-001`, and `run-shell-001`. These do not retroactively replace main's identities.

## Reconciliation with the supplied brief

- #279 is already repaired on the stack. Issue comments bind fail-closed and axis-scale regressions to native run46237137515 / ee74db8. Remaining scene occlusion and coverage limits are not closed by that repair.
- #281 is newer than the brief. It records successful native tests that omitted archived live-motion images. The repair and downloaded-artifact validation are recorded at4186547 / run46269113573. This session has not yet independently revalidated those full artifacts.
- #257, #258 and #260 already have implementations recorded in the existing receipt handoff. Do not create competing patches.
- #278 remains an actionable timestamp-fixture defect. The resolution must demonstrate equal timestamps without assuming Linux implements the creationDate setter, while preserving exact UTC and UTF-8 ordering assertions.
- #280 is partially repaired. Trolley pole and seismic brace have scale-preserving registration fixes. Rack scale and authored Meshy contact roots are owner/specification decisions, not permission to shrink or infer roots silently.
- Art PR descriptions are stale: the current baseline records shipping-family replacements, while initial PR descriptions claim staging only. Consult current catalog bytes, admission records and hashes. This session grants no new admission.

## Work ownership and isolation

Existing local `can/work` checkouts are left on their original branches. New isolated worktrees live under `~/ss-convergence/`:

- `runtime`: principal integration, native verification and bounded runtime follow-up.
- `receipt`: delegated #278 implementation, restricted to archive ordering/fixture coverage and its evidence note.
- `specs`: detached read-only checkout of the exact integrated pin.

No agent may edit another lane's source files. No paid generation, gameplay tuning, assertion weakening, historical-evidence rewrite or approval override is authorized by this ledger.

## Gates

OBSERVED: specs115 still requires review. Specs118 and runtime273 are drafts. The existing detailed merge-readiness report records specification-main reachability and substantive review gates. Refresh these on the exact head before integration. Do not delete parent branches while children target them.

OBSERVED local tools: Xcode26.5, Apple Swift6.3.2, XcodeGen, and Docker executable. Tool presence does not prove usable simulator, running Linux daemon, connected physical device, or acceptance.

NOT_COMPUTABLE at this snapshot: current physical iPhone Release frame-time distributions, human playability, and owner whole-scene acceptance. A job named `device-sitting` is not physical-device evidence.

## Verification and implementation results

### Completed bounded repairs

- Source binding: `72acb763` / runtime PR283, integrated locally as `b9bad034`. Parent reran all six source-binding tests, five runtime audit guards and six architectural guards successfully. Exact historical bytes/dimensions are required. No landmarks or historical evidence changed.
- Camera-space reactions: `a0007deb` / runtime PR284, integrated locally as `32f5d4cc`. Before implementation, four test functions produced 12 expected assertion failures. Afterward, all 23 tests across camera-space, reaction-tracker and held-commit suites passed. Full native `swift test` on the camera-space branch passed 893 tests in 132 suites, exit 0, in 803.320 seconds of tests. This is not a full-suite run of the combined integration branch. Native app selector follow-up is `9b885121` and its compiled equivalent is included locally.
- Receipt timestamps: `4e2f798c` / runtime PR285, integrated as `9d729c08`. Parent reviewed the seam and independently reran the seven native focused tests successfully. Linux setter/readback reproduces the invalid original precondition; 20/20 fixed-suite repetitions (140 executions) and 30 broader receipt tests pass. Full native receipt suite timed out at 900 seconds and is not claimed passing. See `docs/review/receipt-timestamp-278.md`.

### Native evidence

- Baseline shipping Release at `0668465`: `xcodebuild ... -configuration Release ... ENABLE_TESTABILITY=NO SS_RENDERER_TEST_CONDITIONS= build` completed with exit 0 on November 30, 2026. RuntimeAssets verification: zero PNGs and 38 M4As. Log: `$JCODE_SCRATCH_DIR/ss-convergence-evidence/shipping-release.log`.
- Baseline native Debug test compiled the app/test targets but stalled launching the app on task-created simulator `1133BF3F-BB64-4A48-8913-BB3F6C29B61A`. Process sampling showed CoreSimulator `launchApplicationWithID` waiting in `host_support_mig_launch_app`. Cancelled after more than 20 minutes, preserving `baseline-debug.log`, incomplete `baseline-debug.xcresult`, and `native-debug-sample.txt`. No test pass claimed.
- Shut down and rebooted only that task-created simulator. `simctl bootstatus -b` completed. Integrated test build caught an app-only Swift compiler diagnostic on a ternary of static function references; replaced it with an explicit selector closure. The next test attempt compiled but reproduced the same CoreSimulator launch wait (second retained sample: `native-debug-retry-sample.txt`). Stopped after the repeated cause rather than reporting success.
- Separate integrated Debug build completed with exit 0 and `BUILD SUCCEEDED`; retained `integrated-build.log`. This proves compilation, not renderer test execution.
- Retained downloaded live-motion evidence independently validates as `COMPARISON_EVIDENCE_VALID`: four runs, images validated; 36 motion-validator tests passed. Logs: `historical-motion-validation.log`, `motion-validator-tests.log`. This is comparison evidence, not new physical or aesthetic acceptance.

### Continuation verification

On November 30, 2026, full native `swift test` ran against the combined runtime source at `d6205410`: **895 tests in 132 suites passed**, exit 0, 515.211 seconds of tests (592.70 seconds including build). Log: `$JCODE_SCRATCH_DIR/ss-convergence-evidence/integrated-swift-full.log`. The subsequent `29c096ab` changes only CI, a Python wiring guard and a learning. `git diff d6205410 HEAD -- App Sources Tests Package.swift project.yml` was empty, so no runtime/test source drift occurred during this run.

Follow-up defect #287 closes a missing continuous check: the existing `spec-parity` job now fetches exact historical commit `56bf0224fabcf69bc16abf73f19312bf7838e81a` before running all six source-binding regressions. The additive wiring test was observed red before repair. Updated local guards passed 6 runtime-audit + 6 source-binding + 6 architecture + 2 isolation checks. A fresh shallow checkout failed only its historical-success assertion before the fetch, then all six passed after the exact GitHub fetch. See `docs/review/source-binding-ci.md`.

Superseded own CI runs `46332419754`, `46331653286` and `46332610498` were cancelled to free queue capacity. Their cancellation is not a test regression. Current-head checks were preserved. SS-specs119 remains open without an owner decision.

### Final hosted verification and artifact revalidation

Run `46334175199` at exact integration head `661793683fb43cc874be6950d47444f5daf65bda` completed successfully on November 30, 2026. All five jobs passed: Swift, app Debug, app Release, spec-parity and device-sitting. Debug completed at 02:07:49 UTC. Spec-parity includes the exact historical fetch and six new source-binding regressions. The Release shipping build without test hooks also passed.

Downloaded `SSRuntime.xcresult` summaries report **Debug 184 tests, Release 141 tests, zero failures and zero skips**. Device/configuration counts include dynamic-parameter executions (187 and 144 respectively), so those are not substituted for the summary test counts. The Debug Swift Testing log separately reports 144 tests passed in 194.842 seconds; both configuration logs contain `TEST SUCCEEDED`.

Artifacts from that same run:

| Artifact | GitHub artifact ID | GitHub archive SHA-256 |
|---|---|---|
| app-tests-Debug | 15340433836 | 62445a72abac49d3b4cba24ec80190841257384647df4b4fcef0b3d9d7a52fa1 |
| app-tests-Release | 15340246824 | 507eb016f20c55a6b066dea3828e0426361a01c7a7e523123d08d815a4ead111 |

Both were downloaded under `$JCODE_SCRATCH_DIR/ss-convergence-evidence/latest-{debug,release}-artifact`. Full image validation, without `--metadata-only`, ran against `latest-debug-artifact/ss-whole-scene-plates/prop-motion-debug/manifest.json` using the scratch venv and `scripts/validate_prop_motion.py`. Result: `COMPARISON_EVIDENCE_VALID`, four runs, `imagesValidated: true`. Retained output: `latest-motion-validation.log`. This does not certify simulation replay, shipping adoption, multi-occluder behavior, physical-device FPS or visual acceptance.

The scoped repair heads also have all five hosted checks successful: PR283 `72acb763`, PR284 `4b49f6d2`, PR285 `e417580a`. At 02:10 UTC all three and draft PR286 were open with no reviews. Required substantive independent review and the dependent specification stack remain adoption gates. The final evidence commit changes only this ledger and `docs/handoff/NEXT.md`; hosted success is attributed to the exact verified head above, not to a future documentation-only CI run.

### Explicit specification gate

SS-specs issue119 records the armed-mine warning contradiction. Pinned `hud-tutorial.md:80` and accepted D127 intent require `mine.radius + player.radius`, while actual damage uses only `mine.radius`. A warning-only fix would violate pinned intent, and expanded damage would change gameplay. No mine implementation or tests were changed. Owner/specification reconciliation is required.

### Delegation constraint

The user explicitly prohibited Astra subagents on November 30, 2026. No new workers were spawned after that instruction. Existing workers were asked to confirm their model, then stopped when complete or unconfirmed. Parent owns final verification and integration.

All repair PRs remain subject to review and specification-stack reachability. No self-merge, art acceptance, physical-device performance acceptance, or release approval is claimed. Historical CI passes above are not claimed as new local results.
