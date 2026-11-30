# SS stacked merge-readiness report

**Live-motion update, 2026-11-29 14:31 UTC:** runtime #277 head `41865474ea62b5cbc3a56dc46f5f8eb3cf128538`, exact CI `46269113573`, all five jobs pass. Debug XCTest40 + Swift Testing144 and Release XCTest3 + Swift Testing138 pass. Downloaded Debug evidence independently validates all four real touch-controlled full/half and normal/Reduced Motion runs:878 displayed frames,48 paired capture sets, parklet overlap/clear/re-entry/clear, exact opacity/pixel restoration and matching continuation replay digests. Both configurations' previous shipping/static-comparison PNGs byte-match b423a8f. New subtree is Debug-only, so full-directory parity is not claimed. Issue281 records and verifies repair of a passing-test/missing-export defect. This continuation changes only four test/evidence files, not production behavior. Source-root/scale, multi-occluder/lifecycle, production policy, owner acceptance and physical D-020/D-021 gates remain open. No merges or issue closures. Detailed report: `ss-motion-validation/REVIEW.md`. Earlier sections are time-stamped historical snapshots, not assertions about the current head.

**Final comparison update, 2026-11-29 08:56 UTC:** runtime #277 head `b423a8f19821ce0f2cd733931c61eb6128744fae` is pushed and all five jobs in exact-head run `46241898392` pass. Debug Swift Testing144 + XCTest39 and Release Swift Testing138 + XCTest3 pass. Complete Debug/Release scene directories byte-match. BP-009 opaque/.35/restored comparisons prove exact restoration in normal and Reduced Motion, with prior shipping images unchanged. The translucent parklet reveals the Player in this still, but production opacity policy and semantic Meshy ground roots are not adopted. Native evidence corrects rendered dec09 root to arena(869,555), distinct from presentation(872,548); no contracts or placements changed. Physical D-020/D-021, visual/source registration, owner acceptance, draft/review and spec-main gates remain open. No merges or issue closures. Evidence: `ss-visual-verification/b423a8f-REVIEW.md` and committed `docs/review/d104-prop-occlusion-comparison.md`.

**Final integration update, 2026-11-29 07:44 UTC:** all five exact-head jobs in runtime CI `46237137515` passed for `ee74db8`. Debug ran 144 app tests and Release 138, including both new regressions. Both manifests validate the tick1500 legal replay and expected digest. Entire Debug/Release scene directories byte-match. Fresh palette metrics pass proposed bands, but the legal Player body is hidden by the central parklet/bench, and snapshot populations still do not establish complete visible silhouettes. This is documented and posted on #279, not accepted or hidden by reframing. #280 is only partially corrected. Merge remains blocked by visual/registration, owner/device, draft/review and spec-main adoption gates. Final detailed evidence: `ss-visual-verification/ee74db8-REVIEW.md`.

**Integration update, 2026-11-29 07:20 UTC:** specs #118 advanced to `5d559319fc54ff5d42b468c2f1ab40cf5a23e38c` (validate green), and runtime #277 advanced to `ee74db8154c22f4e17daa288737115020bd8e122`. Both commits are pushed, not merged. This supersedes historical no-edit/no-push statements below. Two known procedural ground roots are corrected without scale changes, and #279 capture setup now uses full-axis inputs, a bounded ordinary competent-pilot replay, fail-closed readiness and honest snapshot-count metadata. Current-source Linux verification passed 889 tests in 131 suites, all 20 art tests pass, 13 guard tests pass, and pinned byte parity passes. Historical receipt flake #278 is not fixed by one passing run. Exact-head macOS CI `46237137515` is still running, so prior green CI and old screenshots do not establish this head's acceptance. Rack/Meshy registration, review/draft/spec-main adoption gates and physical D-020/D-021 remain open.

**Final update, 2026-11-29 06:58 UTC:** runtime #276 and #277 are now fully GREEN at their recorded heads. #277 Debug and Release whole-scene artifact directories byte-match. This supersedes pending-CI entries below, not the remaining blockers. Local Swift Linux verification has a reproduced timestamp-test-precondition defect (#278), and the passing scene exporter fails to establish its legal-encounter scenario (#279). All three palette diagnostics are within proposed bands. Final visual convergence, ground-anchor review, approval/draft gates and physical D-020/D-021 remain open. No merges or tracked repository edits occurred. Full evidence: `ss-visual-verification/REVIEW.md`.

Do not delete predecessor branches while child PRs still target them. Retarget children after predecessors land, before branch cleanup.

Snapshot: 2026-11-29 06:29-06:31 UTC (2026-11-28 22:29-22:31 UTC-08:00). Read-only GitHub inspection. No merges, pushes, tracked-file edits, review submissions, or protection changes were performed.

## Decision

**NOT READY for coordinated merge.** No PR in this report is authorized to merge by this report. GitHub reports all 13 PRs OPEN and MERGEABLE, but that describes merge conflicts, not specification adoption, approval, correctness, or product acceptance. **Specs #118 and runtime #273 are DRAFT**, an additional readiness blocker. The other eleven are non-draft.

1. SS-specs #115 is BLOCKED / REVIEW_REQUIRED. Specs main requires code-owner approval. #116-118 appear CLEAN only against their feature-branch bases.
2. All four specs PRs are authored by the sole recorded CODEOWNER, `scrimshawlife-ctrl`. An eligible non-author code-owner review path must be established by authorized humans. Do not try to self-approve or bypass the gate.
3. Every runtime pin below is a commit on the unmerged specs stack, not an ancestor of specs main. Green spec-parity does not prove main adoption.
4. There are unresolved review threads on specs #116/#117 and runtime #263/#264/#265/#274/#277. These are review findings, not independently reproduced defects in this report, and must be dispositioned against the exact proposed head.
5. Runtime #276 has a pending Debug job. Runtime #277 has four unfinished jobs. Neither is all-green.
6. Several art PR descriptions are stale: their heads change shipping sprite atlases despite descriptions claiming staging only. Review current diffs and signed evidence, not the initial PR body.

## Sources and method

Read local SS-specs and SS-runtime `AGENTS.md`/`CLAUDE.md`, specs README and constitution, runtime baseline, and current `agent-context` HANDOFF/STATUS through GitHub. Current upstream names are `Zero-State-LLC/SS-specs` and `Zero-State-LLC/SS-runtime`; some guidance still names the previous personal-owner paths. The team handoff's October 30 merge list is historical and was not used as current PR status.

Live primary evidence came from `gh pr view --json`, GitHub GraphQL reviewThreads, REST branch protection/rules, contents at exact SHA, and commit comparisons. Initial PR JSON and protections are saved in `/home/myslef/.jcode/scratch/ss-merge-evidence/`. Exact queries for additional observations are listed below. Review bodies and PR descriptions are attributable statements, not proof of acceptance. No build/test execution was needed for this read-only report, and no new local test pass is claimed.

## Live PR matrix

Runtime checks means the five returned jobs: `swift`, `spec-parity`, `app (Debug)`, `app (Release)`, `device-sitting`. SUCCESS means the API conclusion at this snapshot only. The job name `device-sitting` is not evidence of a physical-device session.

| Repo / PR | Head SHA | Current base branch | GitHub state | Checks at snapshot | Reviews |
|---|---|---|---|---|---|
| specs #115 | `dc4c7ccc02294dd8c916ee59a0cf44dd1ad64311` | `main` | BLOCKED / REVIEW_REQUIRED | validate SUCCESS | None |
| specs #116 | `0e0290eda4eb66792cf215f4ba52f0f95ebbd357` | `intent/receipt-contract-reconciliation-20261115` (#115) | CLEAN | validate SUCCESS | Codex COMMENTED, 3 unresolved threads |
| specs #117 | `fdbfa65a90cb02c7ffe0945898589c851b93856a` | `feat/stage1-civic-seam-25d-specs` (#116) | CLEAN | validate SUCCESS | Codex COMMENTED, 2 unresolved threads |
| specs #118 | `edeb2226c8ab9840eb4dcfaf3cd29980a0125e56` | `feat/stage2-rules-015-specs` (#117) | CLEAN / DRAFT | validate SUCCESS | None |
| runtime #235 | `0132c250f78180aa74802f9a243ad559022aaf39` | `main` | CLEAN | 5/5 SUCCESS | None |
| runtime #263 | `ecac7b86a52d759cf40cbdae5ad1984da2e6864d` | `fix/receipt-v2-contract` (#235) | CLEAN | 5/5 SUCCESS | Codex COMMENTED, 2 unresolved threads |
| runtime #264 | `76a79da7021d46a5ca9ac0aab3b0964878518903` | `feat/stage1-civic-seam-25d-runtime` (#263) | CLEAN | 5/5 SUCCESS | Codex COMMENTED, 2 unresolved threads |
| runtime #265 | `ab3747f4b942c4b33acfffc09ac897e1c36dbbc3` | `feat/stage2-rules-015-runtime` (#264) | CLEAN | 5/5 SUCCESS | Codex COMMENTED, 2 unresolved threads |
| runtime #273 | `9bb2b877340399e6f5c222e001397bc01ab3eb68` | `feat/arch-governance` (#265) | CLEAN / DRAFT | 5/5 SUCCESS | None |
| runtime #274 | `959b4b92acbf79641f90ba1efde6eb2389808441` | `feat/player-source-pipeline` (#273) | CLEAN | 5/5 SUCCESS | Codex COMMENTED, 1 unresolved/outdated thread |
| runtime #275 | `bfa87cf6331ad942bca299df4d7e6ed1627e8680` | `feat/camera-source-pipeline` (#274) | CLEAN | 5/5 SUCCESS | None |
| runtime #276 | `e9df0bbb288424851a3058c1fb13cb6ce7cabe63` | `feat/enemies-standard-pipeline` (#275) | UNSTABLE | 4 SUCCESS; app (Debug) IN_PROGRESS | None |
| runtime #277 | `7ddb43207161905c57a80b07636fd2fd8c8859d7` | `feat/elite-boss-pipeline` (#276) | UNSTABLE | device-sitting SUCCESS; swift/spec-parity QUEUED; Debug/Release IN_PROGRESS | Codex COMMENTED, 1 unresolved thread |

The latest #276/#277 checks were read at approximately 06:31:10 UTC. #276 run is `46231063061`, Debug job `141246732780`. #277 run is `46233360482`, jobs: swift `141253886274`, parity `141253886324`, Debug `141253886251`, Release `141253886244`, device-sitting `141253886053`. Initial saved #277 JSON precedes Debug starting, so it shows that job QUEUED. Neither state is SUCCESS.

## Approval and policy blockers

**OBSERVED:** specs main protection requires one approving review and code-owner review, dismisses stale approvals, enforces administrators, and requires the `validate` check. Strict up-to-date checking is false, but that is not permission to skip post-retarget integration checks. Conversation resolution is not a protection requirement. main CODEOWNERS is `* @scrimshawlife-ctrl`. All four specs PR authors are that same account. No APPROVED reviews were returned for any of the 13 PRs. No review requests were present in the queried PR metadata.

**Action:** obtain an authorized governance solution for eligible non-author code-owner review before scheduling these specs merges. Possible compliant paths need human ownership, for example an already-authorized additional code owner or correctly re-authored PRs reviewed by the owner. Do not grant yourself authority, alter protection, use admin bypass, or misrepresent an owner's prose acceptance as a GitHub approving review. Changes to heads can invalidate approvals.

**OBSERVED:** runtime main branch-protection endpoint returned 404 `Branch not protected`, and branch rules returned `[]`. Specs branch rules also returned `[]`, but its classic protection above is active. Runtime CODEOWNERS at main returned 404. This means no queried GitHub protection enforces runtime approvals, not that organizational authorization or spec-first policy disappears. Runtime #235 explicitly requires specs #115 first and owner authorization.

## Exact pin reachability

Specs main was `983a4ca3427bd8a9d30056bccf356fe0f715312e`. For each pin, `GET repos/Zero-State-LLC/SS-specs/compare/<PIN>...main` returned `behind`, `ahead_by:0`, and main as the merge base: main is behind the pin, so the pin is NOT an ancestor of main. All pins exist and are ancestors of specs #118's head (or identical to it). Runtime #264's older pin is specifically two commits behind the current #117 head.

| Runtime PR | Actual SPEC_BASELINE pin at its head | Required specs adoption | Commits main is behind pin |
|---|---|---|---|
| #235 | `dc4c7ccc02294dd8c916ee59a0cf44dd1ad64311` | #115 | 41 |
| #263 | `0e0290eda4eb66792cf215f4ba52f0f95ebbd357` | #116 | 43 |
| #264 | `91631e59e9afa1d053c5a62775ca4adb35286a22` | #117 includes this older Stage-2 pin | 45 |
| #265 | `fdbfa65a90cb02c7ffe0945898589c851b93856a` | #117 current head | 47 |
| #273 | `bb391385a01c62e9800b7ceaee75c78291f3149e` | #118 Player admission commit | 51 |
| #274 | `83e9be6d7d2bdfc58740b115677b27034f77453d` | #118 Camera admission commit | 52 |
| #275 | `e4767438efeded15f0b0247470e02a6c13fa605d` | #118 Standard Enemy admission commit | 53 |
| #276 | `1254d281967314151ffeaca8752e5925ad487940` | #118 Elite/Boss admission commit | 54 |
| #277 | `edeb2226c8ab9840eb4dcfaf3cd29980a0125e56` | #118 current head | 55 |

**Critical distinction:** `scripts/spec_parity.sh` at runtime #277 fetches the exact pin by SHA with depth 1, then verifies pin consistency and contract/fixture byte parity. It does NOT fetch specs main or execute a main-ancestry check. Consequently green parity is compatible with every pin in this table still being unmerged. The adopted-spec requirement comes from repository baseline/governance and explicit dependency policy, not an existing main-reachability assertion in this script.

**Action:** after the associated specs merge, prove the exact pin is reachable from specs main. A history-preserving merge commit keeps existing pins reachable. Specs repository settings allow merge commits, squash and rebase. Squash/rebase can replace the pinned commits: do not assume identical files imply reachable identity. If the chosen merge method rewrites history, coordinate runtime repinning to the adopted SHA and revalidate all identity carriers, byte parity, fixtures and descendant branches before any runtime merge.

At minimum the parity guard checks `SPEC_BASELINE.md`, `Sources/SurveillanceCore/ContractVersions.swift`, `Sources/SurveillanceCore/Resources/SPEC_PIN.txt`, and the bundled `contracts/asset-catalog-001.json`. Search the full branch for the old SHA as well, including CI/docs. Do not blindly repin an older stage to the final #118 tip: the latter contains later asset-contract changes and may invalidate an earlier branch's byte parity. Treat #264's older Stage-2 pin as deliberate evidence to review, not automatically interchangeable with #265's newer one.

## Actionable merge sequence

This is the order to use ONLY after approval, review disposition, current-head CI and authorized merge readiness are established. It is not a request or authorization to execute it.

1. Specs #115 into specs main. Verify `dc4c7c...` reachable, rerun/recheck required validation, then runtime #235 into runtime main after owner authorization and five current-head jobs succeed.
2. Retarget specs #116 to specs main after #115 lands, inspect the incremental diff, obtain eligible code-owner approval, and merge. Verify `0e0290...` reachable. Retarget runtime #263 to runtime main after #235 lands, reconcile its review threads, check all five jobs on the resulting integration, then merge if authorized.
3. Retarget specs #117 to main after #116 lands, resolve/reconcile Stage-2 findings, approve and merge. Verify BOTH `91631e...` and `fdbfa6...` reachable, or repair pins deliberately. Runtime #264 then #265 can follow in order, each retargeted to main only after its predecessor lands and with its own review/CI disposition.
4. Specs #118 must first be deliberately marked ready by an authorized operator after its draft work is complete. Retarget it to main after #117 lands. Review its full current scope, not just its old Player-intent title/body, get required approval, and merge. Verify all five art-stage pins reachable.
5. Runtime #273 must first be deliberately marked ready after its draft work is complete. Runtime #273 -> #274 -> #275 -> #276 -> #277, sequentially, retargeting each to runtime main after its predecessor lands. Require exact-head checks, current shipping-asset acceptance evidence and review resolution. #276/#277 must finish successfully first. Preserve boundaries between code merge, art admission and physical acceptance.

Alternative safe ordering: merge the four specs PRs sequentially first, then all nine runtime PRs sequentially. The same pin and review checks still apply. Do not merge a child PR into its still-open parent feature branch merely because GitHub says CLEAN. Do not squash the entire stack through #118 or #277 to evade per-PR approvals or dependency review. Recheck descendants after any upstream edit, rebase, merge or retarget.

## Review disposition worklist

These are OBSERVED unresolved GitHub review threads. `isOutdated` only means the diff location became outdated, not that the issue is fixed. Green tests do not close a thread. Independently reproduce or inspect the present head, attach exact evidence, and resolve only with an accountable disposition. Repository guidance calls for an issue if CI/tests/validators are defective, not weakened tests to manufacture green.

| PR | Thread IDs | Required disposition |
|---|---|---|
| specs #116 | `4725187556` (P1), `4725187559` (P2), `4725187561` (P1) | Projected viewport versus frozen authoritative view box; invert Y compression as well as stick rotation; reconcile eight-frame enemy locomotion with acceptance/plan/tasks retaining sixteen. |
| specs #117 | `4725447323`, `4725447328` (P2) | Prove fair extraction pursuit sockets/delivery under SpawnFairness; prove Court containment including route around closed gates. |
| runtime #263 | `4725206557` (P1, outdated), `4725206560` (P2) | Verify current visual-language decoder matches shipped keys; verify enemy occurrence facing is captured in camera space at event time. |
| runtime #264 | `4725460190` (P1), `4725460192` (P2) | Independently reviewed Stage-2 golden digests and identity migration; mine warning radius must match actual damage predicate. Do not assume older-comment claims remain true at the current head. |
| runtime #265 | `4725863694`, `4725863698` (P2) | Settle/clear transient VFX and camera shake before idle redraw suppression; bind landmark coordinates to the measured source-image resolution/hash. |
| runtime #274 | `4730005941` (P2, outdated) | Verify deterministic critical spark position for whole-family versus individual-frame regeneration, record evidence and resolve if fixed. |
| runtime #277 | `4730326833` (P2) | Verify upright prop ground-anchor registration against authored normalized Y=0.125, not bounding-box centering. |

Thread source pattern: GitHub PR discussion anchor `discussion_r<id>` on the indicated repo/PR. These findings are not formal CHANGES_REQUESTED reviews. Even where GitHub does not enforce conversation resolution, unresolved substantive findings remain practical readiness work.

## Art scope and acceptance cautions

**OBSERVED:** current diffs for #273-277 include shipping `App/Assets.xcassets/*.spriteatlas` PNGs. #273 changes the Player atlas, #274 Camera, #275 standard enemies, #276 Captain/Daemon, and #277 environment atlases. Their original bodies say shipping resources are untouched pending sign-off, which is no longer a reliable statement of current scope. #235's description names old pin `194ded...` while current baseline is `dc4c7c...`. #265's description says `91631e...` unchanged while current baseline is `fdbfa6...`.

The #277 baseline records owner sign-offs for Player, Camera and Standard Enemy adoption and explicitly leaves physical iPhone D-020/D-021 acceptance open. Such repository records are evidence that a sign-off is recorded, not a fresh independent owner verdict by this report. The #118 accepted intent itself says acceptance authorizes specify and separates Gate T, Gate P, family production and admission. Neither an accepted intent nor a bot COMMENTED review substitutes for code-owner merge approval.

**Action:** update stale PR summaries as part of authorized follow-up, verify per-family provenance/production-admission records against the actual asset hashes, and distinguish candidate/admitted shipping content. Confirm Elite/Boss and Environment sign-off records separately before declaring them accepted. This report does not grant art, device, performance, pacing, human-playtest, expansion, or release acceptance.

## Reproducible read-only checks before execution

```bash
# Inspect live metadata and checks again, do not rely on this time-bound snapshot.
gh pr view 115 -R Zero-State-LLC/SS-specs --json headRefOid,baseRefName,mergeStateStatus,reviewDecision,reviews,statusCheckRollup
gh pr checks 276 -R Zero-State-LLC/SS-runtime
gh pr checks 277 -R Zero-State-LLC/SS-runtime
# Repeat for every PR after any head/base change.

gh api repos/Zero-State-LLC/SS-specs/branches/main/protection
gh api repos/Zero-State-LLC/SS-specs/rules/branches/main
gh api repos/Zero-State-LLC/SS-runtime/rules/branches/main

# PIN...main: reachable iff comparison is identical or ahead with behind_by == 0.
# behind or diverged does not establish PIN as an ancestor of main.
gh api repos/Zero-State-LLC/SS-specs/compare/edeb2226c8ab9840eb4dcfaf3cd29980a0125e56...main \
  --jq '{status,ahead_by,behind_by,merge_base:.merge_base_commit.sha}'

# Exact runtime authority, repeat with each runtime head from the matrix.
gh api 'repos/Zero-State-LLC/SS-runtime/contents/SPEC_BASELINE.md?ref=7ddb43207161905c57a80b07636fd2fd8c8859d7' \
  --jq .content | base64 -d
```

For reviews, query `repository(owner:"Zero-State-LLC",name:"SS-specs" or "SS-runtime").pullRequest(number:N).reviewThreads(first:100)` with `isResolved`, `isOutdated`, and comment `path/body/url`. The inspected thread sets were all smaller than 100.

## Scope limits

This report verifies merge metadata, approval configuration, dependency bases, pin ancestry, check conclusions and observed review state. It does not independently prove the review allegations, rerun CI, inspect every art file, or certify physical/human acceptance. All pending checks remain pending in this report. Every gate must be refreshed at the final SHA and target branch before an authorized operator acts.
