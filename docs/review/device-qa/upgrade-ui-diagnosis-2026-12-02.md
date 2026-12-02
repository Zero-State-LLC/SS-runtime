# Upgrade choice UI diagnosis, December 2, 2026

Issue: SS-runtime #305. Scope: reported missing countermeasure choices only. Asset packaging is separately repaired in #304. No countermeasure UI behavior fix is claimed.

## Outcome

**The actual production SwiftUI upgrade host renders at the controlled native Release M-A completion boundary.** The final native regression passes **6 tests / 1 suite, zero failures or skips**, with **8 device-expanded executions** including the existing three-choice parameterization. Actual xcresult summary was fetched and inspected, not inferred from xcodebuild exit status.

No product UI cause was demonstrated. The owner-reported natural physical run remains unresolved as to whether final M-A completion was reached, physical touch/VoiceOver activation, and title/pause overlay layering. Do not close #305 or claim physical acceptance from this bounded host test.

## Product path inspected

- `Simulation+Encounters.swift:92–97` sets `upgrade.pending` and `.upgradeSelectionPending` on final M-A completion. No new trigger or gameplay behavior was introduced.
- `GameScene.swift:1113–1117` synchronizes the selection model from the authoritative snapshot outside `#if DEBUG`. The idle-gate redraw key includes pending state. `chooseUpgrade` at `907–916` accepts one neutral-input choice.
- `GameContainerView.swift:114–124` composes the same observed model into `UpgradeSelectionView`, above gameplay. Release removes autopilot, not this host or synchronization.
- Existing tests exercised scene/model choice logic and pre-presented host bounds, but did not assert actual rendered choice UI. That coverage gap was recorded in #305.

## Final regression and its limits

`WeaponUpgradePresentationTests.shippingOverlayRendersAllChoicesAfterMACompletionAndDismissesAfterChoice` mounts the production `UpgradeOverlayHost` in an explicitly connected, key `UIWindow` at 844×390 points. It requires:

1. A raster negative control before publication, with unchanged scene tick and no choice heading.
2. Actual scene update completing primed M-A, followed by the rendered choice heading.
3. All three card names from `UpgradePresentation` across native raster/OCR captures at the real `UIScrollView` top, middle and end.
4. The existing scene choice boundary selecting Signal Jammer, followed by absence of the rendered heading.

A separate basic known-visible SwiftUI Button validates the raster/OCR detector. Existing neutral-input/frozen-clock tests still exercise all three choice indices. The new visual test does **not** claim native touch or VoiceOver activation, full `GameContainerView` title/pause layering, a natural full-length playthrough, or physical-device acceptance. The fixture primes M-A, but completion and presentation publication occur through actual `GameScene.update`.

The only production source delta is making `UpgradeOverlayHost` internal rather than private for `@testable` native composition access. No product logic, gameplay, rules, contracts, bundled fixtures, assets or project configuration changed in this lane.

## Preserved failed probes and diagnosed causes

| Receipt | Actual outcome and interpretation |
|---|---|
| `upgrade-release` | App and test targets compiled for both simulator architectures. No test assertions executed. Sample at17:46:52UTC showed CoreSimulator `host_support_mig_launch_app` waiting. Interrupt did not unwind it, then own process was terminated, exit143. |
| `upgrade-release-retry` | Isolated simulator reboot recovered app launch. Exit0 but fetched xcresult **totalTestCount0** because the method selector omitted Swift Testing parentheses. Not a pass. |
| `upgrade-release-suite` | Corrected suite selector actually executed5 tests:4 passed/1 failed/0 skipped. New public UIKit accessibility traversal returned no upgrade button nodes despite pending model state. Product absence was not inferred. |
| `upgrade-control-raster` | Actual6 tests:4 passed/2 failed/0 skipped. Both new AX assertions failed. The known-visible basic Button is unmistakably rendered in PNG and recognized by Vision OCR, yet the same public AX collector returned0. Thus the new collector was experimentally falsified as a SwiftUI absence detector. Actual shipping-host PNG/OCR also visibly showed the upgrade heading and cards. Red assertions were retained through this control experiment. |
| `upgrade-raster-regression` | Actual6 tests:5 passed/1 failed/0 skipped. All three rendered card labels through actual scroll and post-choice absence passed. Only the initial negative phase failed: before the explicit test tick, the primed encounter had already advanced during the initial async mount yield and the UI was already presented. Its initial pre-presentation `SKView.isPaused` flag did not prevent the observed autonomous callback. |
| `upgrade-raster-held` | **Passed:6/0/0,8 device-expanded executions**, exit0. The fixture now holds through production `GameScene.setPaused(true)` before/after presentation and during async capture. `update` begins with its `runPaused` guard (`418–419`), owned synchronously by `setPaused` (`398–416`). The test releases only synchronously around its explicit ticks. Both negative assertions remain, with an added unchanged-tick assertion. |

Replacing the experimentally invalid new AX collector and correcting demonstrated async fixture timing did not weaken an established product assertion. All original failed receipts remain retained.

## Final evidence

Root: `../delivery/device-20261202/` (local, outside git).

- `upgrade-raster-held.log`, `upgrade-raster-held.xcresult`, `upgrade-raster-held-summary.json`: actual **Passed, total6, passed6, failed0, skipped0**, device-expanded8 passed. Suite execution20.677s, command exit0, completed18:08:55UTC.
- `upgrade-raster-held-rasters/`: six native PNGs, six OCR text files and `SHA256SUMS`: `upgrade-before`, `upgrade-top`, `upgrade-scroll-0`, `upgrade-scroll-1`, `upgrade-after`, `known-button-control`. PNGs are2532×1170 pixels at844×390 points. Before/after OCR files are both0bytes, while the three presentation captures collectively contain Signal Jammer, Ricochet Pulse and Ghost Step.
- `upgrade-ui-rasters/`: preserved detector-falsification actual/control PNG/OCR and hashes. `upgrade-raster-red-rasters/`: preserved first raster-transition failure images/OCR and hashes. Original logs, xcresults and fetched summaries remain beside them.
- `swift test --filter ProtectedUpgradeSelectionTests`:7 tests/1 suite passed, exit0, retained `upgrade-core-targeted.log`. Swift syntax parsing and scoped `git diff --check` also passed.

Changes remain uncommitted for coordinator integration. No further native runs are needed for this bounded diagnosis. Physical acceptance and the original natural-run report remain separate open evidence requirements.
