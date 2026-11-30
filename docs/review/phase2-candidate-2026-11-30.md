# Phase II playable integration candidate

Updated November 30, 2026 UTC. Engineering delivery, not merge, art, gameplay-change or release approval.

## Candidate and adoption

Continue PR286 on `fix/convergence-native-evidence`. Shipping build source is `db4f0473e50bf213fc36595d17fbee22c00b4289`; additive legal-route capture source is `7c118b315a5bc0bc24f1b63a92d4d0ce40ddf9e6` (initial exporter `b0fdca20`, publication repair `a600f277`, daily-seed/visible-boss attempt `f50910f8`, declared perception-driver repair `d281f89c`, terminal-card readiness `7c118b31`). Commit `1c498612` adds an independent packet validator and CI regression wiring. These change tests/tooling only. Specification pin remains `5d559319fc54ff5d42b468c2f1ab40cf5a23e38c`. No specification identity or production asset was changed in this phase.

The full exact-head table remains in `convergence-2026-11-30.md`. Refreshed PR metadata confirmed its parent stack. Adoption order is:

```mermaid
flowchart LR
 S115[Specs115 receipts] --> S116[Specs116 presentation] --> S117[Specs117 gameplay] --> S118[Specs118 controlled sources]
 R235[Runtime235 receipts] --> R263[Runtime263 presentation] --> R264[Runtime264 gameplay] --> R265[Runtime265 architecture]
 R265 --> R273[Runtime273 Player] --> R274[Runtime274 Cameras] --> R275[Runtime275 standard enemies] --> R276[Runtime276 elite and boss] --> R277[Runtime277 environment] --> R286[Runtime286 candidate]
 R283[Runtime283 source binding] -. patch equivalent .-> R286
 R284[Runtime284 event facing] -. source equivalent .-> R286
 R285[Runtime285 timestamps] -. implementation equivalent .-> R286
 R289[Runtime289 HUD and archive QA] -. cherry picked once .-> R286
 S118 -. pinned authority .-> R286
```

PR289's three commits became `2b21d2b7`, `4a22fdd5`, `db4f0473`. `git diff 3b0de58f db4f0473` is empty; `git cherry` identifies all three as equivalent. Preserve PR289 for substantive independent review, not a second integration path. PR283's patch and PR284's implementation are already included. PR284's later app closure fix matches candidate `App/GameSession.swift` exactly. PR285's implementation is included, with later historical evidence retained in its review note. Do not reapply these patches or discard their independent red evidence.

Specification adoption is sequential 115→116→117→118, followed by the dependent runtime stack with exact pin/reachability checks. This does not authorize merging. Keep parent branches while children target them. Specs119 is an unresolved issue, not an adopted contract. Pinned `decisions.md:413-420` D122 supersedes D121 / Specs92, and `visual-assets.md:63-65` records the hostile keylined mine ring. Do not merge stale #92 atop that decision. Specs63 remains an unapproved audio proposal, outside this candidate. No unrelated audio replacement was admitted.

## Playable delivery

Local delivery: `~/ss-convergence/delivery/phase2-db4f0473/`.

| Package | SHA-256 |
|---|---|
| `SSRuntime-Device-Release.zip` | `2579a6d81cfdb3ae86371eee1736e8220a1d134c5a4d3b8168df12c8ce4a293d` |
| `SSRuntime-Simulator-Release.zip` | `8cc36ce5156d9d58529b40a46d93ef93ea361dd5e24fad882d3eb90a8813080e` |

Both shipping Release builds passed with `ENABLE_TESTABILITY=NO` and empty `SS_RENDERER_TEST_CONDITIONS`. Both contain zero duplicate RuntimeAssets PNGs, 38 M4As and no test bundles. Device signature verification passed. Existing phone Documents and Library were privately backed up before updating the app. Installation and normal no-argument launch succeeded on the connected iPhone 17 Pro, iOS 26.3.1; the process was confirmed running. This proves installation and launch only, not complete human play or acceptable frame pacing. No uninstall, data reset, TestFlight upload or release occurred.

Exact commands, package checks and install guidance are in delivery `README.md`. Private device identifiers, app backups and provisioning data stay outside git.

## Verification ledger

Evidence root: `$JCODE_SCRATCH_DIR/ss-convergence-evidence` (on this machine `~/.jcode/scratch/ss-convergence-evidence`). Historical failures are retained, not overwritten.

| Check | Exact attribution / result |
|---|---|
| Pinned specification validation | 34 JSON artifacts, 11 schemas, 35 contracts, 64 indexed files passed; `phase2-spec-validation.log` |
| Specification parity | Passed; `phase2-parity.log` |
| Full native Swift | db4f0473: 900 tests / 133 suites passed, 606.642 seconds test execution; `phase2-swift-full.log`. Follow-up core-identical source rerun November30 at05:00 UTC:900 tests/133 suites passed in455.235 seconds; `phase2-final-swift.log`. App-only capture tests are not part of SwiftPM. |
| Automated sitting scenarios | db4f0473: 1 test passed, 192.305 seconds; `phase2-device-sitting.log`. Not physical-device evidence. |
| Acceptance registry | Existing exact 121-gate census/no-duplicates check and AcceptedGateCensusTests passed in the full native run. Registry membership does not mean every physical/human gate passed. |
| Legal-route exporter compilation | b0fdca20 and a600f277: native Debug build-for-testing passed; `phase2-capture-build.log`, `phase2-capture-publication-build.log` |
| Hosted exact-head checks | Capture7c118b31/run46357276342: all five jobs passed, finishing Debug at06:00:34 UTC. Downloaded xcresults: Debug186/Release143 passed, zero failures/skips. Historical a600f277 and f50910f8 runs succeeded in all five jobs; detailed attribution below. |
| Art reproduction | Pinned Blender4.2.5: Player, Camera, standard-enemy and elite/boss suites pass 4 tests each. Environment has 2 exact-image hash assertion failures in its 4-test suite, tracked as #291. Anchors/scales and existing catalog/runtime/atlas consistency pass. `phase2-art-tests-path-fixed.log`, `phase2-environment-tests.log`. Investigation is separate from owner admission. |
| Linux amd64 replay subset | b0fdca20 production/core source: 38 tests / 13 suites passed, 611.504 seconds; `phase2-linux-parity.log`. Immutable Swift image `sha256:5e2497a9505e5136e2f5bd49d2509ac833a7e6c2c345b2893c61602def9e20f6`, separate build volume. T901 reproduced three times and matched native arm64 tick17559/success/digest exactly. Not the full 480-run pacing qualification. |

## Legal-route artifact publication repair

Run46349287518 / b0fdca20 Release xcresult reports 143 tests passed, zero failures/skips; `exportLegalRouteMilestones` itself passed in134.507 seconds. Nonetheless, downloaded `app-tests-Release` lacked every new route PNG, replay and manifest. This red delivery result is preserved in `phase2-route-archive-red.log`; a green test badge did not qualify the missing packet. Follow-up a600f277 publishes the complete explicit file list to the existing host artifact directory, independently of test order, with throwing writes and byte equality checks. Boss-combat predicates additionally require a telegraph whose owner matches the authoritative boss ID. No production behavior or existing test assertion was weakened.

## Hosted timeout and independent packet checks

Historical run46348293362 / db4f0473 finished red: xcresult summary reports184 passed,1 failed,zero skipped. `PropOcclusionMotionTests.testLivePropEntryExitReversalAndRestoration` exceeded180 seconds for half-speed/reduced motion. Its downloaded observations nevertheless reached tick1748/done after182.257 seconds between first and last displayed callback. All six phases appear. That later observation does not erase the XCTest failure. Issue292 tracks the discrepancy. No timeout, route requirement or assertion was relaxed, and these instrumented durations do not establish shipping performance.

The cheaper validator worker's revised result passed its19 tests and the older real packet, but parent inspection still found unbound replay seeds, rejection of the new daily seed, hardcoded backing dimensions and missing cross-plate identity checks. The parent replaced that draft with a smaller validator and33 independent fixture/mutation tests, passing under normal and optimized Python. Existing6 runtime-audit and7 motion-input regressions also pass. `scripts/validate_legal_route.py` binds exact profile seeds, replay/run/terminal digests, contiguous ticks, per-plate setup and variants, filenames and missing-milestone census. It reports filename-to-SHA256 mappings and explicit metadata/PNG-header-only limits. It does not replay Swift or claim image readability. Both Python modes are wired into spec-parity CI in1c498612.

The actual a600f277 Release packet passes the parent validator with144 PNGs and3 replay files. Its missing census remains `network-blackout` and `failure`; it is not mislabeled complete. f50910f8 adds the daily seed and requires all authoritative boss sprite-canvas corners inside the viewport margin, recording rejected attempts. This is canvas containment, not freedom from HUD overlap or occlusion.

Exact f50910f8/run46354876311 Release xcresult reports143 passed,zero failed/skipped. Downloaded148 PNGs pass metadata/file validation, full Pillow decode and nonblank-image checks. Manifest SHA256: `0ac1a5335acb5caed2f31954935386ef643f607597fcd5018a666c7de73cebd2`. The packet covers13/14 milestone types, still missing `failure`. All three profiles succeeded: competent tick17559, loud19493, daily firstRun18187. It is retained under delivery `legal-route-f50910f8-release/`, not overwritten or mislabeled complete.

Parent diagnosis: PacingProbe supplies firstRun with15-tick-delayed snapshots and advances the pilot during upgrade selection, whereas the exporter supplied current snapshots. d281f89c mirrors the established driver and additionally requires daily firstRun failure at tick19681 with a captured failure milestone. Native build-for-testing passes. Parent image inspection also found terminal success panels with a title/buttons but no run-card rows, because a fresh paused GameScene had not run its terminal idle lifecycle. Issue293 records the red image. 7c118b31 calls the existing terminal idle update, requires nonempty real RunCard rows, and proves unchanged tick, command count and authoritative digest before capture. Native build-for-testing passes. Neither patch changes production gameplay or constructs synthetic results rows. Hosted final Debug and Release verification both passed and are recorded below.

Parent inspected f50910f8 ordinary-command boss combat, dense encounter, network blackout and success images. Boss combat shows both actors and an orange telegraph but its right-hand caption/tile competes with the boss. Dense M-C has a readable central actor, several enemies around the edges, broad plain roof surfaces and repeated Lockdown labels. Blackout text is visible but the boss is offscreen in that milestone. Static image checks cannot establish animation quality or whole-scene acceptance.

### Verified final Release packet

Run46357276342 at exact capture source7c118b31 completed Release with143 passed,zero failed/skipped. Its independently downloaded packet validates144 PNGs and3 replay files, covers all14 required milestone types, and has an empty global missing census. Every image verifies, fully decodes and is nonblank under Pillow12.3.0. Manifest SHA256: `f75fae90fe4a9035168db11163943465601e6b87994c0f04596684e8a3a96c04`.

| Profile | Terminal tick | Outcome | Digest |
|---|---:|---|---|
| competent, seed1 | 17559 | success | `2898e8d24d5594d45759947148f51c8abe600d33dcf586dd815ec8ef3a4fba83` |
| loud, seed1 | 17421 | failure | `aa992e7806d1a3475b8713aec34945468279286f5c5d2b3a2b2a7b707f3667d8` |
| firstRun, daily seed9972847794717746389 | 19681 | failure | `46b9a90376eab770a336565e6e9ee72de004dd49d16beee82136aca8e58e9ab8` |

The changed loud route follows the corrected pilot advancement during upgrade selection. Production simulation, assets and specification identities are unchanged. Parent directly inspected final success and firstRun failure images: success shows4:52/7 cameras/Lockdown; failure shows5:28/8-of-8 Network Blackout/Lockdown with Rehearse Court, Restart and Share. Real results rows are now populated instead of the historical empty panel. This establishes captured terminal UI content, not button interaction or human comprehension.

The delivered gallery is `~/ss-convergence/delivery/phase2-db4f0473/legal-route-7c118b31-release/index.html`. Versioned reproduction steps are in `legal-route-packet.md`; `package_legal_route.py` stages copies, verifies unchanged file identities, decodes images and refuses existing output paths. Its source/run labels remain explicitly caller-supplied; downloaded GitHub metadata and xcresult are retained separately. All14 snapshot milestones do not constitute whole-scene/motion/physical acceptance.

## Independent review-packet tooling slice

While final native Debug was running, commit `8e8afc76a3a5b55a2d3d09c5cc9417cbe33baff6` adds versioned PNG decoding/gallery publication, pinned optional review dependencies, reproducible commands and normal/optimized CI checks. Parent's12 packaging tests and33 metadata-validator tests pass in both modes without skips. A clean Pillow12.3.0 virtual environment successfully packaged the actual final Release packet. All149 final-gallery references and12 delivery-root references resolve locally. The worker's original tests skipped missing-Pillow behavior and did not actually inject copy failure or invoke the CLI, so they were replaced rather than accepted on reported pass count. No App/Core source or asset byte changed. Tools-only run46361772210 spec-parity passed at05:52:51 UTC, including the new publication-boundary step. Its full workflow and later documentation-only workflows are not represented as complete. Native test and artifact evidence stays attributed to7c118b31.

## Final Debug verification

Exact capture run46357276342 completed all five jobs successfully, final Debug job at06:00:34 UTC. Downloaded `phase2-final-debug/SSRuntime.xcresult` reports186 passing tests, zero failures/skips (`phase2-final-debug-summary.json`). Independent full `validate_prop_motion.py` validation passed all four streams with image decoding enabled. This is instrumented comparison evidence, not physical FPS or visual acceptance, and does not erase historical #292.

The exact Debug route packet also packages successfully with `--require-complete`:144 decoded nonblank PNGs,3 replays, all14 milestone types. Manifest SHA256, every image SHA256 and every replay SHA256 equal the final Release packet byte-for-byte. Local gallery `legal-route-7c118b31-debug/index.html` is linked alongside Release, with historical incomplete packets preserved. The shipping package SHA256 values were rechecked and still match the delivery table. No latest-docs commit is misrepresented as the source of these native artifacts.

## Gameplay quality: measured behavior, not an aesthetic verdict

Daily seed 9972847794717746389, UTC date 2026-11-02, Ricochet Pulse: natural lower-bound failed at 5:28 / integrity 0; natural-style succeeded at 5:16 / integrity 32; sneaky succeeded at 4:22 / integrity 17 (GHOST/SWIFT); loud succeeded at 5:19 / integrity 19 (BLACKOUT). These reproducible scenarios demonstrate successful and failed complete-run paths and distinct stealth/aggression outcomes. They do not establish satisfying combat, first-time comprehension, balanced upgrades or replay desire.

Seed1 competent Ricochet finished successfully at tick17559. Native replay repeated three times with digest `2898e8d24d5594d45759947148f51c8abe600d33dcf586dd815ec8ef3a4fba83`. The additive #290 exporter records ordinary inputs and first-reaching snapshot predicates across competent/loud/firstRun profiles, checks terminal replay equality, serializes and reloads command logs, and explicitly reports missing milestones. Scenario-seeded states are forbidden. A snapshot predicate does not prove on-screen visibility, readable motion or human playability. Staged dense fixtures remain staged.

No gameplay balancing or product-scope changes were made. Human evaluation must still assess movement/touch responsiveness, enemy differentiation, damage anticipation, meaningful surveillance/camera destruction, upgrade choices, encounter pacing, boss/extraction payoff, failure clarity and desire to replay.

## Visual review and admission

Historical before/after packet: delivery `visual-comparison/index.html`, with exact source/run and image hashes in `manifest.json`. Prior source66179368/run46334175199 versus current sourcefbe0fd93/run46343062739. This is not mislabeled as a new b0fdca20 capture. Parent checked 16 image hashes and every HTML image reference. Both-handed SE plates show repaired controls inside the image. Static review does not certify gesture usability or animation timing.

Canonical reference: pinned specs `docs/review/phase4/street-corner-approved-concept.png`, identified by `benchmark-production.md`. Parent inspected that image and current legal-M-A and staged-dense plates. The concept has textured masonry, worn paving, strong inked edges and a clearly readable central actor. Current legal-M-A has more uniform building planes and clean repeating paving; the central bench dominates the player marker and actors near the top overlap the HUD. The dense staged plate makes the central actor readable, but contains large bare roof planes and duplicated lockdown emphasis. These are visual differences requiring owner review, not permission for mass regeneration, changed collision, invented art approval or automatic UI removal. Existing occlusion/ground-root and whole-scene gates remain open.

Schema-derived `art-inventory.json` inventories actual catalog entries, clips, source masters and SHA-256 equality of catalog/runtime/atlas bytes:

| Family | Catalog frames/assets with runtime paths | Byte mismatches | Admission interpretation |
|---|---:|---:|---|
| D129 Player | 204 | 0 | Catalog records originalAccepted; no fresh owner acceptance inferred |
| D130 Cameras | 16 | 0 | Same |
| D131 standard enemies | 520 | 0 | Same |
| D132 elite/boss | 384 | 0 | Same |
| D133 environment | 40 | 0 | Same; generated source recipes differ from actor Blender masters |

The initial cheaper worker inventory was rejected because it guessed schema counts and omitted D132. Its self-tests were not acceptance evidence. The parent replaced it with schema-derived inventory and actual file hashing. No additional generated assets, atlas replacements or new admissions occurred. Existing Player directions, clips and timing are enumerated rather than restarted. `art/player/provenance.json` records Gate P `APPROVED_BY_OWNER_2026-11-29` and family `ADOPTED_SHIPPING_2026-11-29`, with 204 frames across idle, move, settle, dodge, recover, hurt, defeat, extraction and complete. Respect these historical approvals: do not request the same neutral-pose approval again or restart production. They do not automatically approve every current whole-scene composition, motion sequence or subsequent alteration.

## Instrumented motion review

The delivery `motion-review/` contains chronological actual displayed-frame sheets and timestamp measurements from historical sourcefbe0fd93 / run46343062739. Parent inspected the first twelve full-speed normal samples: the actor remains identifiable beside the bench, but the small framing and sampled pose jumps cannot establish natural cadence or foot-contact quality. Four streams contain154/150/259/238 callback images. Their instrumented median callback gaps are0.375/0.311/0.327/0.277 seconds and maxima3.337/4.035/3.124/3.695 seconds. These are screenshot-instrumented callbacks, **not shipping frame times**, and cannot diagnose or close physical stutter. The manifest itself excludes multi-occluder, scene-edge, building-transition, corner and restart/removal qualification. No comparison-only prop-fade policy was admitted.

## Reproducibility blocker #291

The environment red result was reproduced rather than normalized away. MacOS arm64 Blender4.2.5 produced identical mismatching hashes on two independent invocations. Parent scalar image comparison confirmed trolley pole differs at 2/81920 pixels (maximum RGB delta1) and seismic brace at 10/131072 (maximum delta3), with identical alpha. These are decoded-pixel differences, not merely PNG metadata/compression. A separate checksum-verified Linux x64 Blender4.2.5 container also failed: trolley hash `2c5b601750c02a97a2d5a15e93de81481b5d96f36faba9c01912bd6e4390b147`; brace orthographic scale `3.218318223953247` versus canonical `3.218318462371826`. Retained `phase2-environment-linux-tests.log` includes Pillow10.2.0 / NumPy1.26.4; macOS diagnostic used Pillow13.0.0 / NumPy2.5.5.

The prior reproduction note locates its original export environment on another machine but does not identify its full CPU/library/encoder environment. No assertion, tolerance, canonical hash or approved asset was changed to hide this red evidence. Exact reproduction is **not qualified**. Recover the original export environment or obtain explicit review of a deterministic export-contract repair. Current source/catalog/runtime/atlas consistency and owner visual approval are different questions. The tiny numerical difference is not itself permission to relax the contract.

## Performance report

There is no valid physical frame-time distribution from this phase. Game Performance attachment failed with exit13, reporting a device-boot timeout despite CoreDevice reporting booted and the app running. A second attempt using Time Profiler and device/process names failed with the same Instruments timeout. Logs: `phase2-device-profile.log`, `phase2-device-profile-retry.log`. Stopped this cause after two attempts. No fabricated FPS, stutter resolution or physical qualification is claimed.

The earlier local CoreSimulator launch failure was already reproduced twice and remains recorded. Hosted native runners supply automated renderer evidence, not physical performance. Sustained shipping Release play, repeated sessions, thermal/memory behavior, interruption recovery and baseline iPhone12 distributions still require usable physical instrumentation and human execution. Historical owner unplayability remains unresolved.

## Consolidated owner decisions and remaining work

| Gate | Current / recommended resolution | Alternatives and consequences | Exact authorization needed |
|---|---|---|---|
| Mine geometry, Specs119 | Warning radius is 42+14=56 while damage center radius is42. Recommend warning-only alignment to42, preserving damage and replay identities. | Explicit predictive-warning contract keeps56; expanded damage changes gameplay and requires identity/digest migration. | Approve authoritative spec reconciliation before runtime changes. |
| Bike rack / environment roots, runtime280 | Preserve authored scale and exact source anchors. Review in-engine size and contact points together. | Regenerate or alter scale only under accepted art change, not arbitrary shrinking. | Owner-approved proportion/root target and separate asset admission. |
| Player / other family visual review | Preserve recorded November29 Gate P approval and shipping-family adoption. Review current displayed motion and whole-scene interactions separately. | Targeted source repair only after specific remaining feedback; do not restart already approved production. | Acceptance of remaining whole-scene/motion findings, and separate admission for any future changed asset. |
| Whole-scene quality | Current imagery remains below concept in material richness and actor hierarchy in some scenes. Recommend targeted review, not acceptance by test count. | Approved targeted revisions may change art/composition, not authoritative geometry silently. | Scene/animation visual acceptance, with missing legal views resolved. |
| Mine ring Specs92 / audio Specs63 | Treat92 as superseded by D122; exclude63 pending its own approval. | Reopening either requires explicit new intent, not ancestry-based merge. | Owner/tracker disposition, not inferred merge approval. |
| Integration | PR286 contains unique scoped fixes once. Preserve independent review of child patches and adopt specs/runtime in DAG order. | Defer adoption while continuing non-gated evidence work. | Substantive independent review and explicit merge authorization. |
| Environment reproducibility #291 | Canonical asset hashes remain consistent, but unchanged source export fails on macOS arm64 and Linux x64. | Recover canonical original environment, or review a deterministic export-contract repair. Do not silently introduce tolerance or replace approved hashes. | Original export-environment access/provenance or authorized reproducibility-contract decision. |
| Physical performance | Installed shipping build is ready. Instruments connection failed twice. | Another authorized physical runner can qualify; simulator cannot substitute. | Reachable/unlocked Instruments-capable device session, baseline iPhone12 and human playtest availability. |
| Release | Candidate only. No public release or deployment. | Continue internal candidate review. | Separate release approval after technical, visual and physical gates. |

Exact capture-source artifact validation is complete. Next work is the unresolved owner/device/independent-review gates; do not start new art/gameplay changes or self-merge. No gate is closed by documentation, build success or another gate's approval.
