# V1 bounded HUD visibility repair

Date: November 30, 2026. Status: corrected implementation under native validation, not visual acceptance.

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
- Correction `1c093a82664f8ff02118d961f0c0cd5f1773f671` reduces only reference panel height22 to18 to reserve native stroke clearance. Glyph/font, caption floor, simulation, control geometry and all assertions remain unchanged. Hosted full-coverage run `46505495262` is pending. No corrected-source native pass is yet claimed.
- Comparison tooling `e1eb7a482bbf2c65bab2198759b2bd428f836f38` adds a fail-closed selected boss/dense packet publisher and mutation regressions. It verifies complete input route packets, immutable replay/tick/digest/upgrade parity, measured after geometry and original image bytes. Caller-supplied source labels and absent original camera scalars remain explicit limitations.

## Native comparison requirements

Capture instrumentation retains actual badge/glyph/control/caption AABBs and boss attack/ring AABBs, without changing the session tick, command count or digest. Competent boss evidence is pinned to the original selected tick 12795. Captures include selected upgrade, logical/backing sizes and, in the new candidate, actual render camera and crop. Earlier baseline manifests lack explicit camera scalars. Do not fabricate those measurements or claim scalar camera parity when absent. Replay/digest parity, unchanged camera source and original images must remain separately identifiable.

Measured AABB separation is conservative geometry evidence, not pixel-mask visibility or authoritative collision. Original native images must be opened and independently reviewed. No implementation-side check closes owner/human gates.

## Next actions

Complete corrected-source native validation with unchanged assertions. Inspect actual xcresult summaries and boss/dense images. Package a SHA-pinned, hash-verifiable before/after comparison with explicit limits, then request a new independent visual review. Preserve the first candidate's two real native failures and separate historical `b82cdf19` 187/188 motion timeout/open issue292. Local launch failures are not the cause of the hosted assertion failures.
