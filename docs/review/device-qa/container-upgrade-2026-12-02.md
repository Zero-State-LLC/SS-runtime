# Full-container upgrade raster regression, December 2, 2026

## Final disposition: extension not shipped

The corrected full-container fixture has **no passing result**. After the repeated build-lock gate, the coordinator inspected the sole remaining `container-upgrade-active-1827` run. Its compile completed, but a process sample at18:32UTC showed `host_support_mig_launch_app` waiting in CoreSimulator. The coordinator cancelled that existing run, launched no further retry, and restored `App/GameContainerView.swift` and `AppTests/WeaponUpgradePresentationTests.swift` to their committed tested state. Only the unvalidated extension was reversed, not any established test or assertion.

The proposed extension remains outside git in `../delivery/device-20261202/container-upgrade-unvalidated.patch`, SHA-256 `b19eb072dc0377585ecd9396663508c5acd557d2044dc7becee492193c6f4742`. Red logs/results, raster captures and the launch sample remain beside it. The diagnostic device build of the unvalidated extension was signature/resource checked but **not installed**. The phone remains on the earlier validated graphics replacement and original source hashes. No full-container pass, countermeasure behavior fix or physical acceptance follows from this attempt. Existing committed isolated-host6/0 evidence remains separate and unchanged.

## Scope

Native Release simulator regression of the actual `GameContainerView` composition, not an overlay-only replacement. The internal dependency-injection initializer supplies a deterministic scene and started state. Explicit `init()` preserves ordinary app state defaults, with no launch flags or gameplay hooks.

The bounded `WeaponUpgradePresentationTests` suite reuses the previously validated visible Button raster/OCR positive control and production `scene.setPaused` fixture. The new test checks the initially absent upgrade heading, the mounted production SpriteView, authoritative M-A completion, visible upgrade heading and all three card names through real UIScrollView offsets, and production pause callback rendering while the choice remains pending and ticks stay held.

## Execution

The first attempt (`container-upgrade-raster-1822`) exited 65 before any tests because a stopped duplicate worker left an orphan build holding the shared derived-data database. Only that duplicate process was terminated. The lock was verified released before retry. The log and result remain preserved.

The second attempt (`container-upgrade-raster-1823`) built successfully and ran seven tests: the existing six passed, but the full-container test could not advance from playing to pending. Initial negative raster, held tick, and actual SpriteView mount checks passed. Diagnosis: the real container reads `scenePhase` on appearance, and the native hosted window did not supply an active phase. `GameScene.update` correctly refuses playing ticks for an inactive scene and requests pause. The fixture now supplies `.environment(\.scenePhase, .active)` and explicitly checks scene activity and one authoritative tick. No product guard is weakened. Red raster evidence is copied to `container-upgrade-1823-red-rasters`.

The pause stacking oracle requires all five pause labels over the opaque full-screen upgrade backdrop while selection remains pending. It does not assume the heading is physically covered, which varies with responsive layout.

The active-environment retry (`container-upgrade-raster-active-1828`) exited 65 before tests with the shared build database locked again. Process inspection found a new concurrent `container-upgrade-active-1827` xcodebuild, PID 65508, parent 65504, started around 18:27:42 UTC, which was not launched by this lane worker. The database owner was SWBBuildService PID 66467. The coordinator was notified immediately. **Stopped at the repeated-cause gate without another retry.** There is no passing full-container result from this worker. Existing six-test success in 1823 is not promoted to full-container acceptance.

At 18:32 UTC, monitoring found concurrent `container-upgrade-active-1827` PID65508 had exited before test completion. Its log contains only two completed tests and stops during the parameterized native choice-boundary test. There is no test-result footer. `xcresulttool get test-results summary` exits64 because the result bundle has no `Info.plist`. The monitor wrapper's exit0 means only that the process disappeared, not that xcodebuild passed. The termination cause and xcodebuild exit status were not captured by this worker. No further build was launched after the repeated-lock gate.

Simulator slot: `B32D928D-7A1C-410F-A093-BFFB1368701B`. All evidence is under `delivery/device-20261202` outside the device repository. Derived data reuses `upgrade-derived`. Prior red evidence is not removed. Final fixture contains an active lifecycle environment but that corrected fixture has not been validated by this worker. Concurrent writes were observed, including a duplicated scene-activity assertion, and require coordinator reconciliation before shipping.

## Restored shipping product, 18:34 UTC

After excluding the extension, an ordinary signed iPhoneOS Release rebuild succeeds with1192 catalog/hash/dimension-valid PNGs and strict/deep signature verification. The preserved38-M4A and zero-autopilot framework/symbol checks also pass against that actual product. `App/GameContainerView.swift` returns to SHA-256 `4be1ebcce6067032822adaee05453d68a327b2674602bb131f2a961ecb33dd03`, matching the installed repair source. The rebuilt executable is `8e56a331ebcae0d1f39e8cfca2de01a6e2cab78b3b10ec234d9d536d5bbd0da4`, **not byte-identical** to the17:43 installed executable and not installed. Do not repin the phone to that local binary. Logs: `../delivery/device-repair-20261202/restored-shipping-build.log`. The earlier installed receipt retains its original observed identity.

## Limitations

This is connected UIKit-hosted SwiftUI raster/OCR evidence on one simulator size. It does not establish physical device touch, VoiceOver activation, natural-run timing, owner acceptance, or title/settings transitions. Upgrade submission/dismissal retains separate existing overlay-native and authoritative boundary coverage. No physical device actions, commits, or shipping steps are performed by this lane.

## Additional worker evidence, 18:33 UTC

The independently dispatched `session_unicorn` worker also attempted the assigned lane. Its `container-upgrade-1821` process was terminated with SIGTERM (exit143) during compilation. Its `container-upgrade-1823` retry failed before tests because the other lane worker's `container-upgrade-raster-1823` process owned the same build database. These are infrastructure/ownership failures, not passing tests or product assertion failures.

After inspecting the actual 1823 failed result and production inactive-scene guard, this worker added the active lifecycle environment and explanatory activity assertion. Concurrent edits also added a second activity assertion and one-tick check. `container-upgrade-active-1827` built and began executing the native suite, but was externally cancelled at18:32:41UTC (`bg` terminal status: Cancelled by user) during the parameterized choice-boundary test, before any full-container result was observed. No final suite success is claimed. Its log, partial xcresult and source SHA256 receipt are preserved. Both source hashes still matched the receipt at18:31:53UTC. This worker did not cancel either worker's native builds and will not retry after the repeated external-termination cause.

`swift test --filter ProtectedUpgradeSelectionTests` passed7 tests/1suite in0.068s, exit0, recorded in `container-upgrade-core-1821.log`. Scoped `git diff --check` passed. This selected core run is not a full core rerun or native full-container acceptance. No commits or physical-device actions were performed. Coordinator reconciliation of duplicate lane dispatch is required before another native attempt.
