# V1 bounded HUD visibility repair

Date: November 30, 2026. Status: both independent lanes delivered (visual 6120781518, code 6122993549), no blocker; original Debug failure retained; owner gates open.

## Independent CODE-V1 review, December 1, 00:27 UTC

Review **6122993549** by `prabu-openclaw`, **COMMENTED**, pinned to `1c093a82` versus `39b5772b`. No blocking defect in the changed HUD/code/tooling delta. Scope confirmed through the compare API: no camera, simulation, asset, contract or Resources change. Caption floor preservation, the 162-case matrix, original-tick pinning and the publisher's fail-closed checks were reviewed. The reviewer did not rerun the Xcode suite.

Non-blocking findings: (1) compact-band constants are duplicated inline between product and tests; (2) the badge x clamp has no explicit safe-area lower bound; (3) camera identity rests on captured parameters and labels are unauthenticated, as already stated. Findings 1 and 2 are left for owner disposition rather than altering the reviewed, natively validated source. The #292 timeout, owner visual/physical acceptance, V2/root/art, export NOT_QUALIFIED, spec adoption and merge remain open.

## Consolidated native checkpoint, November 30, 22:28 UTC

All five jobs succeeded in each later run below. Both native artifacts from each run were downloaded and their actual xcresults inspected, not inferred from CI badges. Each actual Debug summary reports **189 passed / 0 failed / 0 skipped**; each Release summary reports **146 passed / 0 failed / 0 skipped**.

| Tested documentation head | Hosted run | Debug artifact | Release artifact |
| --- | --- | --- | --- |
| `77e2b45505b3e29a48a9e66421af1f77e1446001` | `46513864646` | `15427982748` | `15425937706` |
| `001f560c092523b9b9794ccfcad8b22ae6d51b5c` | `46516532642` | `15428929460` | `15427191275` |
| `d7d5cb7af423105e4c3c7be7f02b332b0ff2509f` | `46519388907` | `15429547037` | `15428163330` |

For every Debug occurrence, the unchanged full motion validator returned **COMPARISON_EVIDENCE_VALID**, **4 runs**, **imagesValidated: true**, not metadata-only. Both configurations of every occurrence passed full decoding/nonblank/hash checks for144 legal-route PNGs, three replay identities and all14 milestones. All148 route packet files (manifest,144 PNGs,3 replays) are byte-identical across these six configurations and the original corrected1c093a82 Release packet. Route manifest remains `d4673c900d692aced79a1737fee66dfb7912030a879b1f249bb05f79b66d7a69`. Exact-run artifact provenance, xcresult summaries and motion validation JSON are retained under `../delivery/d134-v1-hud-repair/hosted-{77e2b455,001f560c,d7d5cb7a}-*`. The full renderer/test/Core/resource/script/CI diff from1c093a82 throughd7d5cb7a is empty.

These are later passing occurrences on unchanged tested source, **not root-cause diagnosis, timeout repair or erasure** of run46505495262's actual188/1/0 and incomplete failed motion packet below. Keep #292 open. Python image validation does not certify simulation replay, shipping performance, physical/human acceptance or adoption. PR298 receipt7293333011 and issue292 receipt7293333675 record the first later pass; the remaining occurrences are consolidated here rather than recursively committing each docs-only CI completion.

Independent **CODE-V1** is now fallback-claimed, not unclaimed: P's actual top-level Buzz claim `b9f3b8b742a38a54cf28ce4e742fa8fb8ed3f24e16c44f37990ceecc85e2b8f1` and update `2e1a26c713fff242487b10ec465a3d28dc6d6cae3eeeed2f01a78a7c52e9f8f4` schedule his SHA-pinned COMMENTED review at1c093a82 versus39b5772b unless Galadriel claims by approximately22:46 UTC. Claim acknowledged in718ef5c9. Actual substantive code findings remain pending. Timing-race/nondeterminism is a hypothesis, not established root attribution. Visual review6120781518 remains separately complete and pinned1c093a82, not repinned to these documentation heads. All V2/root/art/export/physical/human/adoption/merge gates remain unchanged. No merge or issue closure authorized.


## New preserved Debug recurrence, November 30, 21:36 UTC

Exact corrected HUD source `1c093a82664f8ff02118d961f0c0cd5f1773f671`, hosted run **46505495262**, downloaded Debug artifact **15426222648**: actual xcresult **188 passed / 1 failed / 0 skipped**, 189 total, result **Failed**. The overall run is **FAILURE**, not green. Source evidence: `../delivery/d134-v1-hud-repair/debug-1c093a82-red-receipt.md` and `../delivery/d134-v1-hud-repair/hosted-1c093a82-debug-summary.json`. Preserved recurrence receipts: issue **292**, comment **7292644987**, and PR **298**, comment **7292645667**.

`PropOcclusionMotionTests.testLivePropEntryExitReversalAndRestoration` exceeded its unchanged **180-second** expectation, `speed-half-normal live entry, reversal and clearance`. This repeats the signature tracked in open #292. Motion test source has an empty diff against `b82cdf19`. Neither root attribution nor a HUD cause is established. No timeout, assertion or coverage was weakened.

Retained motion data are **UNVALIDATED_OBSERVATIONS**, not a complete successful packet:

| Stream | Callbacks | DisplayTime span | Final phase / tick |
| --- | --- | --- | --- |
| full-normal | 162 | 123.971397458s | done / 1644 |
| full-reduced | 162 | 111.086546458s | done / 1644 |
| half-normal | 250 | 186.115364750s | exit / 1717, no done |

Half-reduced observations and the final four-stream manifest are absent. Root freshly ran the full unchanged motion validator against this retained packet: **INVALID**, missing `prop-motion-debug/manifest.json`, **exit 1**. This is the expected fail-closed result for an incomplete failed packet, not a validator defect or a motion-validation pass. This is an **incomplete failed motion packet**, not a late successful capture or full motion-validation pass. Screenshot-instrumented callback spans are not shipping frame times or physical performance measurements. Root cause remains unproven beyond the observed timing/capture failure.

Separate bounded evidence remains valid: Release actual **146/0/0**; a fresh `package_legal_route` execution fully decoded all **144** Debug legal-route images, retaining the same manifest `d4673c900d692aced79a1737fee66dfb7912030a879b1f249bb05f79b66d7a69`. All144 Debug legal-route PNGs are nonblank and hash-checked, all14 milestones validate, and fresh verification proves all **148** same-head Debug/Release packet files byte-identical: one manifest,144 PNGs and3 replays. P's independent static-image review **6120781518** stays pinned to `1c093a82` and the unchanged Release-derived archive. Neither Release nor the visual review overrides red Debug or supplies missing motion evidence.

Already-running docs-only occurrences `77e2b455` / `46513864646` and `001f560c` / `46516532642` exercise unchanged App/AppTests/Core/scripts/CI source, per the retained empty source diff from `1c093a82`. Any later pass is a later occurrence, **not diagnosis, timeout repair, a fix or erasure of this failure**. No redundant old-head rerun was launched. Changed-code/regression review remains open. Preserve #292, original failures and all V2/root/art/export/physical/human/adoption/merge gates. No merge or issue closure is authorized. Earlier pending-Debug statements below are historical checkpoints superseded by this result only.


## Authority and scope

Owner accepted `intent/2026-11-30-v1-hud-visibility.md` at `2026-11-30T19:39:48.085Z`. This supersedes only the earlier wait-for-V1-implementation-approval instruction in `docs/handoff/NEXT.md`. Independent review `6117381457` and the original **36/100 BLOCK** remain preserved.

The change is confined to `App/HUDRenderer.swift`: retain the existing badge width, identity, glyph/font, accessibility copy, HUD-scale mapping and lifetime, but render a shallow panel in the upper HUD band. Reserve a 12-point gap from the unchanged pause control. Keep the previously reviewed caption floor based on the historical reference badge, rather than moving captions upward into the vacated boss-ring area. Bundled reference geometry and every contract byte remain unchanged.

No simulation, replay commands, milestone selection, camera, props, collision, asset bytes, source roots, export hashes or identity versions change. V2, mixed-style owner art admission, export **NOT_QUALIFIED**, physical/human playability and dependent-stack adoption/merge remain separately gated.

## Validation record

- Original native competent boss image inspected: tick 12795, 704x326 logical viewport, 2112x978 backing pixels. The opaque square overlaps the visible ring/attack area.
- New renderer regression matrix covers three viewports, two hands, three HUD scales, three safe-area sets and three upgrades, 162 combinations. It checks unchanged glyph/font/identity/accessibility, badge and glyph containment, clearance from meters/captions/controls, exact unchanged control-layout fields, caption-floor preservation, expiry and unchanged simulation digest.
- Initial baseline build exposed a new test-harness error: `ControlLayout` has no `Equatable` conformance. Corrected the test to compare all five fields, without changing production controls.
- Corrected baseline binary built from unchanged production HUD. The first runner never launched its test host. A diagnostic query overlapping the subsequent simulator restart returned CoreSimulator error 405 with Mach server-died error -308. That response does not establish the original stall's root cause. Logs and xcresult are retained under `../delivery/d134-v1-hud-repair/`.
- Dedicated simulator restarted for a no-build retry of the unchanged baseline matrix and legal-route exports. It also stalled before test execution. A process sample shows a blocked `host_support_mig_launch_app` call. Both local attempts were stopped, with no third local retry and no executed native test result. No product assertion or test timeout was weakened. Hosted CI retains the full native coverage.
- Exact spec parity passed on November 30: all bundled contracts and fixtures byte-match `SS-specs@ec9b35e3b8c9f8a7e61ae42a9c8351850a345589`.
- Full local `swift test` passed **901 tests in 133 suites**, zero failures, in816.399 seconds. Log: `../delivery/d134-v1-hud-repair/swift-test.log`.
- First candidate `ad53c026079aaff5393751cc36a50b93daa91a14`, hosted run `46502378726`, executed real Release tests and failed honestly: actual xcresult **144 passed / 2 failed / 0 skipped** (147 parameterized device passes). The22-point reference panel's native stroked bottom measured21.350006 points against exposure meter top20.756996 and boss attack AABB top18.6134. Both the162-combination placement test and original-tick legal-route visibility test failed. Retained actual summary: `../delivery/d134-v1-hud-repair/hosted-ad53-release-summary.json`. Do not describe this as a runner-only failure or native pass.
- Correction `1c093a82664f8ff02118d961f0c0cd5f1773f671` reduces only reference panel height22 to18 to reserve native stroke clearance. Glyph/font, caption floor, simulation, control geometry and all assertions remain unchanged. Hosted run `46505495262` Release completed successfully. Downloaded artifact `15421284818` is GitHub-bound to this exact source. Its actual xcresult reports **146 passed / 0 failed / 0 skipped** (149 parameterized device passes), including the placement matrix and fixed-original-state legal route. Debug remains separately pending.
- Comparison tooling `e1eb7a482bbf2c65bab2198759b2bd428f836f38` adds a fail-closed selected boss/dense packet publisher and mutation regressions. It verifies complete input route packets, immutable replay/tick/digest/upgrade parity, measured after geometry and original image bytes. Caller-supplied source labels and absent original camera scalars remain explicit limitations.

## Native comparison requirements

Capture instrumentation retains actual badge/glyph/control/caption AABBs and boss attack/ring AABBs, without changing the session tick, command count or digest. Competent boss evidence is pinned to the original selected tick 12795. Captures include selected upgrade, logical/backing sizes and, in the new candidate, actual render camera and crop. Earlier baseline manifests lack explicit camera scalars. Do not fabricate those measurements or claim scalar camera parity when absent. Replay/digest parity, unchanged camera source and original images must remain separately identifiable.

Measured AABB separation is conservative geometry evidence, not pixel-mask visibility or authoritative collision. Original native images must be opened and independently reviewed. No implementation-side check closes owner/human gates.

## Actual native comparison and independent review

The fail-closed publisher produced `../delivery/d134-v1-hud-repair/comparison-39b5772b-1c093a82/`. All144 PNGs in the complete corrected Release legal-route packet were fully decoded, confirmed nonblank and hash-checked. Its three replay identities and all14 milestone types validate. The published packet is explicitly a selected boss/dense subset, not a complete route export.

| Evidence | Identity |
| --- | --- |
| Original source | `39b5772b43297059dc6795d1d15ef253fb367ec9` |
| Corrected native source | `1c093a82664f8ff02118d961f0c0cd5f1773f671` |
| Before full route manifest | `8729872b282fc60c4cc6b329b28e115e9bb44d31d94af68b5dee54a5eb919ba1` |
| After full route manifest | `d4673c900d692aced79a1737fee66dfb7912030a879b1f249bb05f79b66d7a69` |
| Matched competent replay | `651267847997a0be213323c00a6863e62cb2e4187c3ed72ce3071a239af4ca6b` |
| Selected comparison JSON | `cf698cdec17671f25295b9b5082cd9d68be8150570e30b9d2818757a8158a8bf` |
| Review ZIP | `23d56c485d3905f55a9f2f2a50ea2fd0b40d385619847128982c5f3b1d3b1ab7` |

Original images remain2112x978 pixels and corrected hosted images1408x652 pixels, both704x326 logical points. They are not byte-identical across densities. Tick12795 boss and5597 dense match on immutable replay, digest, upgrade and setup identity. Original camera scalars were not recorded, so scalar camera equality cannot be asserted. Direct Git diff of production `App/`, `Sources/`, `Resources/` between the two sources changes only `App/HUDRenderer.swift`, not camera or authoritative code.

The native badge bounds are x578.649994, y0.650009, width55.700012, height17.699997 points. Its measured bottom18.350006 clears the boss attack AABB top18.613434 and the ring AABB top40.320190. Recomputed badge and glyph overlap with each is exactly0 points². One boss and two dense caption rows are actually present and separated from badge/glyph/controls. No absence-as-zero caption claim is needed for these frames.

Implementation-side inspection opened all four actual original native boss/dense PNGs: the old square obscures the boss ring/attack region, whereas the corrected upper-HUD panel leaves that region visible. Caption floor and controls remain visibly retained in these supplied states. This is not independent or owner acceptance. The original36/100 BLOCK, V2, art/root/export/physical/human/adoption/merge gates remain unchanged.

Retrieve the published archive through authenticated Buzz media using its exact ZIP hash, verify before extraction, and open `comparison-39b5772b-1c093a82/index.html`. A new independent review was delivered to P (`prabu-openclaw`) at exact source `1c093a82` in Buzz event `53357e7011b80110dc2f7ac5532ca6798009526b133e6942c557e882b87bbede`, with P's explicit identity mention. Relay accepted the message and the publishing host authenticated download matched both SHA256 and exact ZIP bytes. Actual reviewer-host receipt and substantive findings are not yet claimed.

At the owner's21:08 UTC request, top-level Buzz general message `a37e707f25647cfc84f1ce0ca11776d699f4cb268ac6ced2fb05c2764454e793` requests two nonduplicative lanes at exact source `1c093a82`: P for independent native-image findings, Galadriel or another claiming independent reviewer for the changed HUD/code/regression boundary. Both explicit mentions and relay acceptance are verified, with the same immutable archive attached. This requests reviews, not evidence of a claim, host receipt or approval. Earlier cef01167/b82cdf19 reviews do not silently cover this new HUD change.

## Independent V1 visual receipt, November 30, 21:21 UTC

P (`prabu-openclaw`) submitted review **6120781518**, state **COMMENTED**, at `2026-11-30T21:21:33Z`, exact source `1c093a82664f8ff02118d961f0c0cd5f1773f671`. This is actual substantive independent visual review, not PR approval. His Mac mini review host reports exact ZIP/JSON SHA256 matches and **20/20 per-file hashes verified**, none missing.

Bounded findings: boss ring/dashed radius/attack-cone boundaries are uncovered after the badge relocation, glyph legibility is preserved, boss8/dense13 measured separation checks are clean, supplied caption/control rows are visually separated, and no new clipping/truncation/contrast loss or attack-zone intrusion was observed. Grayscale/deuteranopia pairs also passed his bounded inspection. Verdict: **no visual blocker to the HUD-only repair in these selected boss/dense states**. Owner/human or arbitrary-string/all-viewport acceptance is not inferred.

Provenance clarification: the original **36/100 BLOCK** is the separate kerningcop Lane3 report at9e46d5c2, not a numeric score authored by P in his earlier review6117381457. P's earlier b82cdf19 supplemental review remains **COMMENTED / BLOCKED / DECISION_PENDING** for that earlier candidate, separately pinned. Both records remain preserved.

The changed-code/regression lane requested from Galadriel or a claiming independent reviewer remains **pending**, not supplied by this visual-only review. Corrected full Debug still running at21:23, not claimed green. V2/source-root/art, NOT_QUALIFIED, historical#292, physical/human/adoption/merge gates remain unchanged.

## Next actions

Native follow-through on the three completed source-identical occurrences is complete, including actual xcresults, full motion-image validation and both legal-route packets. Do not repeat finished downloads or create a recursive docs-only CI validation loop. Await P's fallback-scheduled independent CODE-V1 findings, inspect their exact source and address any reproducible blocker without expanding the approved HUD scope. Keep the original corrected-source188/1/0, incomplete failed packet and open#292 distinct from the later passing occurrences. Completed visual reviewer-host receipt/findings6120781518 require no further polling. Preserve initial22-point native failures, V2/root/art/export NOT_QUALIFIED and physical/human/adoption/merge gates. No merge or issue closure.
