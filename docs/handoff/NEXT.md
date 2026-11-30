# Convergence repair handoff

Updated: November 30, 2026 (UTC).

## Owner-approved V1 repair under corrected native validation, November 30, 20:39 UTC

Owner accepted the bounded HUD-only repair at `2026-11-30T19:39:48.085Z`, recorded in `intent/2026-11-30-v1-hud-visibility.md`. This supersedes the older wait-for-V1-implementation-approval sentence below, not any art/root/physical/adoption/merge gate. Initial implementation `ad53c026079aaff5393751cc36a50b93daa91a14` and corrected source `1c093a82664f8ff02118d961f0c0cd5f1773f671` are pushed to PR298. The change reflows only the badge into a compact upper-HUD panel, preserves glyph/identity/accessibility and the reviewed caption floor, and leaves camera, controls, simulation, props, assets and bundled contracts unchanged. Current validation ledger: `docs/review/d134-v1-hud-visibility-repair.md`.

Exact spec parity and Swift syntax parsing passed. Full local `swift test` passed **901 tests / 133 suites** in816.399s. Two local native launch attempts never executed tests and remain separate from the **real hosted Release failures**: initial `ad53c026`/run46502378726 has actual **144 passed / 2 failed / 0 skipped**. The native stroked22-point panel intersected the exposure meter and original boss attack AABB. Correction `1c093a82` reduces only panel reference height22 to18, without shrinking glyphs or weakening any assertion. Corrected full run **46505495262** remains in progress, with Swift/spec-parity/device-sitting already successful at20:39. No corrected native pass or independent V1 acceptance is claimed. Superseded initial/source-tooling runs46502378726 and46503143651 were cancellation-requested after preserving their state and failed Release evidence, to free corrected-source runner capacity. Canceled remaining jobs are not passes.

Local launch diagnostics remain retained: blocked `host_support_mig_launch_app`, with overlapping restart query CoreSimulator405/Mach -308, not a proven root cause. No further local native retry. Do not treat redirected-output watchdog events as failed assertions.

The new 162-combination renderer matrix covers viewport/hand/HUD-scale/safe-area/upgrade variants. Native instrumentation pins the original competent boss tick12795 and measures actual badge/glyph versus ring/telegraph bounds without changing replay timing. Original before source is `39b5772b43297059dc6795d1d15ef253fb367ec9`, with its preserved 2112x978 images. Hosted densities must be labeled, not claimed byte-identical across densities. Original manifests lack explicit render-camera scalars. New captures record them, and the comparison must state that absent baseline camera scalars cannot be asserted equal.

Next: finish actual corrected hosted xcresult/image validation, package the original boss/dense before versus new after, and request a new independent visual check. Fail-closed publisher and31 normal/optimized mutation regressions already pass. Original36/100 BLOCK, V2, source-root/art admission, export NOT_QUALIFIED, issue292, physical/human acceptance and dependent-stack adoption/merge gates remain unchanged. No merge is authorized.


## Independent receipt delivered, November 30, 17:43 UTC: owner decision gate

P (`prabu-openclaw`) completed supplemental visual review **6117381457**, submitted `2026-11-30T17:43:08Z`, state **COMMENTED**, exact reviewed commit `b82cdf19cf552f3a948470e2f325aa60dcf9a083`. Buzz completion event: `8f8d71141d99e5d75b85eb503736265ce668fb317af2188103f4d87b3665ff66`. P confirms all three published archive SHA256 values matched on his own review host before extraction. **Reviewer evidence access and the supplemental review are complete, not visual acceptance.** Exact hashes and findings: `docs/review/d134-visual-block-resolution.md`.

Verdict remains **BLOCKED / DECISION_PENDING**. Bounded caption repair passes the supplied boss/dense after states. V1 remains a pre-existing blocker: opaque badge obscures boss ring/attack telegraph in both before/after frames. V2's reversible diagnostic makes apparent newsbox/Player contact and height inspectable, but shipping controls remain obstructed and source-root/legal/physical acceptance is not established. All nine authored families received apparent in-scene findings at1000 permille, not physical/root measurements. Original kerningcop **36/100 BLOCK**, unknown roots, mixed-style owner art direction, export **NOT_QUALIFIED**, physical/human and dependent-stack adoption/merge gates remain unchanged. No41-percent scale adoption or art/runtime change.

Native/hosted evidence was already completed at later test-only retention head `8898b045f1c2356f937806ce8cff75c665867ad0`: CI `46407187151` all five jobs succeeded, actual Debug188/Release145 zero failures/skips, all14 authored/supplemental files verified and byte-identical between same-head configurations, and full four-stream motion image validator passed. PR298 receipt `7277782385` records that evidence. Hosted1408x652 and published local2112x978 images are different densities at704x326 points, not byte-identical across densities. Do not redownload or repoll completed runs. P's review remains pinned to `b82cdf19` and unchanged published archives, not a later-head approval.

Prior `b82cdf19` Debug187/188 motion180s timeout remains preserved and open in issue292, receipt `7277781967`. The later passing occurrence is not diagnosis or cause repair. No timeout/coverage was weakened.

**Stop review-receipt polling: requested receipt and substantive verdict are now delivered. Next action requires owner approval of a bounded V1 HUD/camera repair scope and disposition of V2/source-root/art admission.** Do not silently move badge/props, replace art, change accepted specs, declare export/playability acceptance or merge. Earlier pending-review/CI statements below are historical checkpoints, superseded by this section only for completion status.

## Hosted evidence retention correction, November 30, 11:08 UTC

Run `46401213614` at `b82cdf19` completed Release successfully. Downloaded artifact `15370674129` reports **145 passed, zero failures/skips** in its actual xcresult (148 parameterized device executions). The authored comparison itself passed in25.794s, but its nested packet is absent from the artifact. This is an evidence-retention defect, not a native-test failure or visual approval. Debug was still running at11:07.

The authored test wrote only to its simulator container. Existing whole-scene tests also mirror to the host `/tmp/ss-whole-scene-plates` used by artifact upload. CI's best-effort lookup of the requested simulator's app container does not guarantee access to the actual test container, including cloned destinations. The correction mirrors all nine authored PNGs, both manifests and all three diagnostic PNGs to the existing host artifact root on Simulator, with throwing atomic writes and exact byte read-back assertions. No runtime/art or capture geometry changes. Focused native Debug passed1 actual test/1 suite in19.530s, zero failures/skips, including read-back assertions for every mirrored file. All three diagnostic PNGs decode/hash-match in normal and optimized Python validation; all nine authored PNGs and all four supplemental files remain byte-identical to the published packet. The diagnostic manifest remains `34468f1a39d75151674307d10ed642e271e4d39b95769d7db15357859851f409`. Exact spec parity passed. Full Swift rerun and corrected hosted artifact validation are still pending, separately from the earlier145-test result.

The10:48 owner-requested Buzz review call is `be9493f3aa21b7b34f86dea0146a6f642b3e6b7613f727dc4fb686411ac2a4be`. At11:07, neither it nor the original review thread/general channel had an independent claim or actual host receipt. Original36/100 BLOCK and every owner gate below remain open.

## Active independent-block resolution, 10:20 UTC owner request

The owner asked to handle the independent visual block rather than continue passive polling. Original kerningcop **36/100 BLOCK** remains intact. New finding-by-finding work order and exact packet access: `docs/review/d134-visual-block-resolution.md`.

Reviewer routing was not established by the old broadcast. `kerningcop` lookup returned no Buzz identity. Galadriel was directly mentioned in reply `35b23b33ade95d1684fdd9e2defddee481fb176639b005d16cd13f2286d48eff`, with authenticated archive retrieval, host-local hash receipt and supplemental verdict requirements. Relay accepted the mention; actual reviewer receipt remains unconfirmed. Do not claim independent acceptance or erase the original findings.

Test-only capture source `04f4b356bb2e51a96bde73ab50eed044a9b154b8` adds a reversible newsbox diagnostic: original shipping control, tree/pole-hidden diagnostic, and byte-identical restored control. Dedicated native Debug run passed1 test in19.812s with zero failures/skips. All three diagnostic2112x978 PNGs fully decode and hash-match. All nine original-family controls remain byte-identical to the original39b5772b packet. Diagnostic exposes the obscured Player/newsbox, but does **not** fix shipping occlusion, measure roots or admit scale/art. No runtime/art changes. V1/V2 remain open.

Supplemental ZIP SHA256 `bda545dd514e873e507cd8daad09075c4474055603044c4ee2605c0dc7cf0251`; native manifest `34468f1a39d75151674307d10ed642e271e4d39b95769d7db15357859851f409`. Retrieve with `buzz media get bda545dd514e873e507cd8daad09075c4474055603044c4ee2605c0dc7cf0251.zip -o newsbox-diagnostic.zip`, verify hash, extract, open `index.html`. Relay round-trip equality verified locally, not on reviewer host. Full Swift suite passed901 tests/133 suites in572.129s, exit0, and exact spec parity passed. New full native/hosted success is not yet claimed. All earlier tracked runs throughf1deed3b completed with independently downloaded Debug188/Release145 summaries, zero failures/skips; do not redownload those as if new evidence.

Next: obtain actual reviewer-host receipt and supplemental findings, monitor the new capture-code CI separately, and bring confirmed art/HUD decisions to the owner rather than silently replacing approved assets or moving badge/props. No41-percent scale adoption, merge or physical/human acceptance.

## Independent Lane 3 BLOCK and packet access, 08:26 UTC

New external report `docs/review/d134-lane3-kerningcop-shipping-sprites.md` arrived in commit `e1d832dc`. It records **36/100, BLOCK**, inspecting shipping sprites against9e46d5c2, not the native comparison packet. Preserve its camera/material/style findings and original verdict. Its missing native evidence on the Windows review host is an access limitation, not proof the packets do not exist. Parent reattached both unchanged original archives in Buzz general message `557fb7dc3ebe428542d260d3cf41c72b2d05c3abbc2af22b4bf74892639c61a5`; relay acceptance and local SHA256 were verified, reviewer-host receipt is not yet confirmed.

Cross-machine download locations (Buzz access may be required):

- [Nine-prop original archive](https://zer0state.communities.buzz.xyz/media/ad92dba0b5b8b2995d41837d8ed52cfafeba0129c8bf60407b56661ee981c445.zip), SHA256 `ad92dba0b5b8b2995d41837d8ed52cfafeba0129c8bf60407b56661ee981c445`. Manifest `efc1eedc425f767817d80b8c82d77c6076b9279e4f6f92978fc346dc61c3a7c2`, nine2112x978 frames, source39b5772b.
- [Original caption comparison archive](https://zer0state.communities.buzz.xyz/media/6ceab33dec2ae13911e7b93888b79e873ae0d65ed362cc8492390bf9253b1a25.zip), SHA256 `6ceab33dec2ae13911e7b93888b79e873ae0d65ed362cc8492390bf9253b1a25`. Original before/after boss and dense frames, manifests and index.html. Different pixel densities are explicitly labeled.

Next reviewer action: download and verify archive hashes on the actual review host, then issue a supplemental in-scene/player-relative/caption verdict. Do not overwrite the original BLOCK or substitute shipping sprites for missing scene evidence. Lowest-alpha padding and a generic0.125 pivot are not original Meshy root measurements; keep ground-plane classification separate. V1/V2 remain open, no41-percent candidate adopted. Owner visual/physical and independent-adoption gates remain open.

CI update: reviewedcef01167/run46370857469 and docs9e46d5c2/run46373270406 both passed all five jobs with downloaded Debug188/Release145 results, zero failures/skips. Reviewed-head route and four motion streams validated. At08:25,82bea0df/run46377286508 had only Debug pending. New report heade1d832dc/run46377857782 is separately tracked; no inherited CI or acceptance claim. See PR298 receipts7272373189 and7272749552.

## Lane pickup and findings, 07:53 UTC

Owner asked us to pick up the open lanes at 07:48 UTC. Lane 1 code/spec and Lane 3 original-image inspection are now completed as **implementation-side checks**, not independent approval. Buzz claim `d7f097ab` notified Galadriel to avoid duplicate work. P retains Lane 2. Detailed findings, exact review pin, source spans and commands: `docs/review/d134-lanes-1-3-followthrough.md`.

Fresh focused Swift run passed 16 warning tests, including armed/imminent boundary cases, and exact specification parity passed. No blocking warning/caption regression identified. Visual inspection confirmed repaired caption/badge text overlap, but retained two medium limitations: **V1**, pre-existing badge occlusion of the boss ring/attack area; **V2**, foreground scenery partly occludes the newsbox comparison and staged Player. Full canvas containment is not unobstructed visibility. Neither visual/physical acceptance nor independent stack adoption is closed.

Both cef01167/run46370857469 and docs-only9e46d5c2/run46373270406 hosted Release artifacts independently report145 passing tests, zero failures/skips. Both144-image route packets fully decoded, with3 replay identities/all14 milestones validated and manifest `9e305ea2772cb378f6413e6a8f995f895da8e281df9244228ec6c0db754ec52b`. Debug remained pending at07:52. Next action: continue CI/artifact monitoring, retain V1/V2 for the owner visual decision, and obtain genuinely independent review before adoption. Approved assets and export hashes remain unchanged; export remains NOT_QUALIFIED.

## Independent review delegation, 07:22 UTC (historical)

Owner approved delegation on November 30, 2026 at 07:21 UTC. Buzz thread `c37bbdfe` records the original request; delegation message `c8215a82` directly notified P and Galadriel. Review pin remains `cef01167abb5e6b41a1dc2718d8098eec6c5d0aa`, with source/tooling `2007a2d4` and immutable PR286 base `5c51d844`.

- **Lane 1, code/spec:** requested from Galadriel. Await an explicit claim and substantive SHA-pinned review. PR286 approval does not extend to PR298.
- **Lane 2, export provenance/tooling:** P claimed and submitted GitHub review `6108225578` at the exact review pin, state **COMMENTED**, not APPROVED. No blocking defect reported in fail-closed tooling. Export verdict remains **DECISION_PENDING** and the retained candidate remains **NOT_QUALIFIED**. Original accepted environment is unresolved. Synthetic boundary tests are not Blender acceptance. Approved bytes and expected hashes remain unchanged.
- **Lane 3, independent visual/evidence:** open for a reviewer to claim. Original comparison archives remain in Buzz posts `7d838f06` and `8970573e`. Independent image findings do not substitute for owner art admission or physical/human acceptance.
- **Our lane, implementation follow-through:** reconcile receipts and hosted artifacts, maintain this handoff, and address reproducible findings separately. Do not represent implementation-side checks as independent review, or move the review pin silently.

At 07:22 UTC, current-head hosted run `46370857469` had successful Swift, spec-parity and device-sitting jobs, with native Debug and Release still in progress. A background `gh run watch --exit-status` is active. Full hosted success and artifact validation are not yet claimed. Next action after completion: inspect both native results and retained artifacts, record exact provenance, and diagnose failures without weakening assertions. No merge or asset-adoption authorization is inferred from delegation approval.

## D-134 approved continuation

The owner accepted the six warning/readability/export decisions on November 30 at 06:10 and 06:11 UTC, then confirmed end-to-end Pocock execution at 06:11:55 UTC. SS-specs PR122 publishes accepted authority at `ec9b35e3b8c9f8a7e61ae42a9c8351850a345589`. Parent specification issue120 has native subissues runtime294–297, each blocked by the published authority ticket specs121. These approvals supersede the mine decision gate below, not independent review, visual admission, physical qualification or merge gates.

Active branch is `feat/approved-readability-decisions`, dependent draft PR298, based on immutable PR286 review head `5c51d844`. Native App/test source is `39b5772b`; later2007a2d4 changes only export qualification path handling. Mine warnings now use existing center-radius damage. Full Swift suite passed901 tests/133 suites in612.078 seconds. Exact spec parity passes, along with33 legal-route validator tests and12 packet tests normally/optimized. Qualification tooling has9 passing clean-venv subprocess tests normally/optimized, but two real Blender4.2.5 exports remain NOT_QUALIFIED against unchanged approved hashes. No art/scale/collision changes.

Fresh dedicated simulator `B32D928D-7A1C-410F-A093-BFFB1368701B` passed the exact-nine-family authored comparison,36-case caption matrix and existing touch-coordinate regression. Nine native authored images (2112x978 pixels at704x326 points) are preserved in `delivery/d134-approved-decisions/authored-prop-39b5772b/`, manifest `efc1eedc425f767817d80b8c82d77c6076b9279e4f6f92978fc346dc61c3a7c2`. Legal-route capture also passed: all4 focused native tests completed in537.272 seconds with zero failures/skips, including495.013 seconds for3 legal routes with Swift replay. Complete local packet `delivery/d134-approved-decisions/legal-route-39b5772b-debug/` has144 decoded nonblank PNGs, all14 milestone types and manifest `8729872b282fc60c4cc6b329b28e115e9bb44d31d94af68b5dee54a5eb919ba1`. Boss/dense before-after states match on tick and digest. This is local Debug evidence, not a hosted run or full native-suite claim. #299 records stale shared-simulator code/resource failure; do not reuse that earlier run. Detailed proof and gates: `docs/review/d134-parent-review.md` and the three D-134 slice review documents. Prior captures below are historical baseline evidence, never proof of this branch.

Review requests and exact original comparison archives were delivered in Buzz general: code/spec `589e80e7` pinned to2007a2d4, export provenance `d9c4ee4d`, authored-scale `8970573e`, caption before/after `7d838f06`. The mine and presentation implementations are ready for independent review, not self-merge. Open gates: export provenance or separately reviewed deterministic correction, owner authored-scale/visual judgment, independent stack adoption, and physical/human qualification. Full hosted CI remains separately tracked and is not inferred from the focused local pass.

## Historical PR286 work

Phase II continuation now uses PR286, branch `fix/convergence-native-evidence`, capture source `7c118b315a5bc0bc24f1b63a92d4d0ce40ddf9e6`. Shipping App/Core/assets remain exactly db4f0473. Test-only follow-ups add viewport-contained boss captures, preserve the declared pilot perception history, and prepare the real terminal run card before imaging. 1c498612 adds independent packet validation and CI mutation checks. Detailed current ledger: `docs/review/phase2-candidate-2026-11-30.md`.

Local full Swift rerun completed November30 at05:00 UTC:900 tests/133 suites passed in455.235 seconds (`phase2-final-swift.log`). Validator33 tests pass normally and optimized, plus6 audit-wiring and7 motion-input tests. Hosted a600f277/run46351592636 passed all five jobs, finishing Debug at05:07:38 UTC; its four downloaded motion streams pass full image validation. This does not erase prior #292 red evidence or supply later capture coverage. The corrected capture source7c118b31/run46357276342 passed all five hosted jobs, completing Debug at06:00:34 UTC. Downloaded summaries report Debug186/Release143 passing tests with zero failures/skips. All four Debug motion streams passed full image validation. Superseded1c498612/d281f89c workflow runs were deliberately cancelled to free runner capacity, not treated as passing.

Historical db4f0473/run46348293362 is red:184 passed/1 failed, the half-speed/reduced prop capture exceeded180 seconds. Retained observations reach done at182.257 seconds. Issue292 preserves that discrepancy; no assertion or timeout changed. Old a600f277 Release route packet validates144 PNG headers and3 replay identities but lacks network-blackout/failure milestones. f50910f8 Release has143 passing tests and148 decoded PNGs, but still lacks failure and shows empty terminal run-card rows. Its retained packet is `legal-route-f50910f8-release/`, not acceptance evidence. The final Release packet has144 fully decoded nonblank PNGs,3 replays and all14 required milestone types. Manifest SHA256 is `f75fae90fe4a9035168db11163943465601e6b87994c0f04596684e8a3a96c04`. Parent inspected populated success/failure run-card rows in `legal-route-7c118b31-release/`; this is static evidence, not human playability or physical acceptance. Final Debug verification also passed: manifest, all144 image hashes and3 replay hashes match Release exactly. Versioned packaging commit8e8afc76 passed12 local regressions normally/optimized and its hosted spec-parity/publication-boundary job. Later tools/docs-only full workflows are not claimed complete. Native source attribution remains7c118b31.

Local review/build delivery remains `~/ss-convergence/delivery/phase2-db4f0473/`. Physical signed Release was installed and launched with data backed up, not uninstalled/reset. Two Instruments boot-timeout attempts failed. Environment reproduction #291 failed on macOS arm64 and Linux x64. Neither blocker was normalized away. Preserve prior Player GateP/family approval and all owner, independent-review, merge and physical/human gates below.

## Earlier HUD follow-through

Latest follow-through: PR289, branch `fix/qa-hud-view-coordinates`, based on the convergence branch below. Source head `fbe0fd931ab91ecfe58ac27b8d8a27b2c05ce00d` fixes camera-child HUD scaling/touch conversion (#288, F-010) and adds bounded receipt/motion QA. Hosted run `46343062739` passed all five jobs, completing Debug at 03:24:55 UTC November 30. Downloaded summaries: Debug 185 / Release 142 tests, zero failures/skips. Local full Swift: 900 tests in 133 suites passed. Refreshed both-handed SE-layout plates show the formerly clipped stick rings and pause control inside the image. Full motion-image validation passed four runs. Exact artifacts, limitations and commands are recorded in `docs/review/hud-view-coordinates-288.md`.

Next action is independent substantive review and dependent-stack adoption, not more implementation or self-merge. Physical-device performance and human whole-scene/playability acceptance remain open. The evidence documentation commit is not represented as independently CI-verified. No new gameplay, art or specification decision was made.

Branch `fix/convergence-native-evidence` integrates the independently scoped registration, camera-space reaction and timestamp-fixture repairs on runtime `0668465`, pinned to SS-specs `5d559319fc54ff5d42b468c2f1ab40cf5a23e38c`. This is not main adoption.

- Runtime PR283: source-bound historical building landmarks, original commit `72acb763`.
- Runtime PR284: camera-space enemy event-facing, original commit `a0007deb`.
- Runtime PR285, branch `fix/receipt-timestamp-278`: original implementation `4e2f798c`, evidence update `e417580a`. Native seven-test focused suite passed independently; Linux suite passed 20/20 repetitions without relying on creationDate setters, plus 30 broader receipt tests.
- Combined native Swift suite: **895 tests in 132 suites passed**, exit 0, at runtime source `d6205410`; subsequent CI/docs-only changes leave that source unchanged.
- Follow-up #287 / `29c096ab`: source-binding regressions now run in the existing CI job with an exact historical fetch. Real shallow-checkout red/green proof and 20 local Python checks pass; see `docs/review/source-binding-ci.md`.
- Exact dependency DAG, prior issues, native command outcomes and retained artifact locations: `docs/review/convergence-2026-11-30.md`.

## Historical baseline gates (D-134 supersessions above apply)

1. Hosted native renderer verification is complete for integration commit `661793683fb43cc874be6950d47444f5daf65bda`: run `46334175199` passed all five jobs, finishing Debug at 02:07:49 UTC on November 30, 2026. Downloaded xcresult summaries report Debug 184 tests and Release 141 tests, zero failures or skips. Current Debug motion evidence independently passed full image validation for four runs. The local simulator launch limitation remains unresolved, but does not invalidate the separately successful hosted execution. The final handoff commit changes documentation only; its own CI is not claimed as completed.
2. Review scoped repair PRs and adopt through the actual dependent stack. Do not self-merge, bypass substantive review, delete parent branches, or interpret candidate specification pins as merged main.
3. Historical SS-specs issue119 mine decision is superseded by the explicit November30 D-134 approval above. New work aligns warnings to unchanged center-radius damage. This does not authorize changing damage or collision.
4. #280 bike-rack scale and authored Meshy roots remain owner/art decisions. No paid generation or new art admission.
5. Physical iPhone Release frame-time distributions, whole-scene acceptance and human playability remain unproven. Simulator/build checks cannot close those gates.

User constraint: do not use Astra for subagents. Existing workers were stopped; use a confirmed cheaper model for any future delegation.

## Prior receipt reconciliation context

Updated: 2026-12-01.

Runtime PR #235 (`fix/receipt-v2-contract`) reconciles `origin/main` (`#234`), pins to `SS-specs` `main` (`c7f750256d0614cfbfe747fc54bdfe75c368eab4`), and folds in the four clean runtime fixes extracted from PR #236 without `.xcresult`/PNG bloat or live-`App/` byte-freeze locks:

1. **Strict v2 Receipts (`D-123` / `T1061` / `F-018`)**: New diagnostic writes emit `run-receipt-002` with `upgrade` recorded as `{ id, contractVersion: "upgrades-003" }` while preserving historical `run-receipt-001` archive recognition.
2. **Accepted Gate Census (`#257`)**: `GateRegistry` enumerates all 121 accepted gates at `c7f750256d0614cfbfe747fc54bdfe75c368eab4` (`A-013A`, `D-022`..`D-024`, `E-021`, `F-018`).
3. **Spec-Parity Checkout Isolation (`#258`)**: `scripts/spec_parity.sh` uses a per-invocation `mktemp -d` checkout cleaned via `trap` and fetches from `Zero-State-LLC/SS-specs`.
4. **Canonical Hashing Acceleration**: `SHA256` uses `CryptoKit` on Apple platforms while retaining `portableHash` as a byte-parity oracle (`SHA256ParityTests`).
5. **Deterministic Socket Ordering (`#260`)**: `PresentationSnapshot.spawnSockets` sorts `enemySpawnSockets` keys by UTF-8 order (`PresentationSocketOrderingTests`).
