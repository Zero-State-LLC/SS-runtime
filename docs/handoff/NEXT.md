# Convergence repair handoff

Updated: November 30, 2026 (UTC).

## Current work

Latest follow-through: PR289, branch `fix/qa-hud-view-coordinates`, based on the convergence branch below. Source head `fbe0fd931ab91ecfe58ac27b8d8a27b2c05ce00d` fixes camera-child HUD scaling/touch conversion (#288, F-010) and adds bounded receipt/motion QA. Hosted run `46343062739` passed all five jobs, completing Debug at 03:24:55 UTC November 30. Downloaded summaries: Debug 185 / Release 142 tests, zero failures/skips. Local full Swift: 900 tests in 133 suites passed. Refreshed both-handed SE-layout plates show the formerly clipped stick rings and pause control inside the image. Full motion-image validation passed four runs. Exact artifacts, limitations and commands are recorded in `docs/review/hud-view-coordinates-288.md`.

Next action is independent substantive review and dependent-stack adoption, not more implementation or self-merge. Physical-device performance and human whole-scene/playability acceptance remain open. The evidence documentation commit is not represented as independently CI-verified. No new gameplay, art or specification decision was made.

Branch `fix/convergence-native-evidence` integrates the independently scoped registration, camera-space reaction and timestamp-fixture repairs on runtime `0668465`, pinned to SS-specs `5d559319fc54ff5d42b468c2f1ab40cf5a23e38c`. This is not main adoption.

- Runtime PR283: source-bound historical building landmarks, original commit `72acb763`.
- Runtime PR284: camera-space enemy event-facing, original commit `a0007deb`.
- Runtime PR285, branch `fix/receipt-timestamp-278`: original implementation `4e2f798c`, evidence update `e417580a`. Native seven-test focused suite passed independently; Linux suite passed 20/20 repetitions without relying on creationDate setters, plus 30 broader receipt tests.
- Combined native Swift suite: **895 tests in 132 suites passed**, exit 0, at runtime source `d6205410`; subsequent CI/docs-only changes leave that source unchanged.
- Follow-up #287 / `29c096ab`: source-binding regressions now run in the existing CI job with an exact historical fetch. Real shallow-checkout red/green proof and 20 local Python checks pass; see `docs/review/source-binding-ci.md`.
- Exact dependency DAG, prior issues, native command outcomes and retained artifact locations: `docs/review/convergence-2026-11-30.md`.

## Gates and next work order

1. Hosted native renderer verification is complete for integration commit `661793683fb43cc874be6950d47444f5daf65bda`: run `46334175199` passed all five jobs, finishing Debug at 02:07:49 UTC on November 30, 2026. Downloaded xcresult summaries report Debug 184 tests and Release 141 tests, zero failures or skips. Current Debug motion evidence independently passed full image validation for four runs. The local simulator launch limitation remains unresolved, but does not invalidate the separately successful hosted execution. The final handoff commit changes documentation only; its own CI is not claimed as completed.
2. Review scoped repair PRs and adopt through the actual dependent stack. Do not self-merge, bypass substantive review, delete parent branches, or interpret candidate specification pins as merged main.
3. SS-specs issue119 needs an owner decision: armed-mine warning uses the explicitly accepted expanded radius, while damage uses center-within-radius. Do not alter either silently or weaken tests to force agreement.
4. #280 bike-rack scale and authored Meshy roots remain owner/art decisions. No paid generation or new art admission.
5. Physical iPhone Release frame-time distributions, whole-scene acceptance and human playability remain unproven. Simulator/build checks cannot close those gates.

User constraint: do not use Astra for subagents. Existing workers were stopped; use a confirmed cheaper model for any future delegation.

## Prior receipt reconciliation context

Updated: 2026-11-28.

Runtime PR #235 (`fix/receipt-v2-contract`) reconciles `origin/main` (`#234`), pins to `SS-specs` PR #115 (`dc4c7ccc02294dd8c916ee59a0cf44dd1ad64311`), and folds in the four clean runtime fixes extracted from PR #236 without `.xcresult`/PNG bloat or live-`App/` byte-freeze locks:

1. **Strict v2 Receipts (`D-123` / `T1061` / `F-018`)**: New diagnostic writes emit `run-receipt-002` with `upgrade` recorded as `{ id, contractVersion: "upgrades-003" }` while preserving historical `run-receipt-001` archive recognition.
2. **Accepted Gate Census (`#257`)**: `GateRegistry` enumerates all 121 accepted gates at `dc4c7ccc02294dd8c916ee59a0cf44dd1ad64311` (`A-013A`, `D-022`..`D-024`, `E-021`, `F-018`).
3. **Spec-Parity Checkout Isolation (`#258`)**: `scripts/spec_parity.sh` uses a per-invocation `mktemp -d` checkout cleaned via `trap` and fetches from `Zero-State-LLC/SS-specs`.
4. **Canonical Hashing Acceleration**: `SHA256` uses `CryptoKit` on Apple platforms while retaining `portableHash` as a byte-parity oracle (`SHA256ParityTests`).
5. **Deterministic Socket Ordering (`#260`)**: `PresentationSnapshot.spawnSockets` sorts `enemySpawnSockets` keys by UTF-8 order (`PresentationSocketOrderingTests`).
