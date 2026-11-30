# HUD view-coordinate QA and repair (#288, F-010)

November 30, 2026. Parent inspected native artifact15340433836 from successful run46334175199 at66179368. Both `04-se-667x375-right-handed.png` and `05-se-667x375-left-handed.png` clip the outer stick ring and right-side pause control. A green simulator matrix checking only abstract ControlLayout dimensions did not establish actual rendered coordinates.

`GameScene.configureHUD` uses a world-scaled HUDProjector (704-unit camera width) while attaching its root directly to the camera. Camera children already render in view-relative coordinates. The repair cancels the projector scale at `hud.root` and converts real UITouch locations through that same root before applying the inverse projector. It does not change camera world framing, ControlLayout, simulation or specification pin.

Native macOS SpriteKit coordinate experiment, three widths and two points per width:
- Before correction: four mismatches. At667pt, expected44 became27.9407. At844pt, expected44 became106.7014. The704pt control passed.
- With inverse HUD root scale: all six points within0.01pt, zero mismatches.
- This isolates the transform cause, not an iOS app execution result. Scratch files: `camera-hud-coordinate-regression.swift`, `hud-probe-red.log`, `hud-probe-green.log` in `ss-convergence-evidence`.

`AppTests/HUDViewCoordinateTests.swift` asserts actual SpriteKit-to-SKView positions of stick, dodge and pause against safe-area touch geometry across667/704/844pt, both handedness modes, and zero/asymmetric insets. It also preserves the704-unit world framing assertion. Native Debug `xcodebuild ... build-for-testing` passed (`qa-hud-build-retry.log`). Initial compile caught an ambiguous `.zero` overload, fixed with `CGPoint.zero`.

Hosted native verification completed on November 30, 2026 for `fbe0fd931ab91ecfe58ac27b8d8a27b2c05ce00d`, PR289, run `46343062739`. All five jobs passed, with Debug finishing at 03:24:55 UTC. Downloaded xcresult summaries report Debug **185** tests and Release **142** tests, zero failures and skips. Dynamic-parameter configuration totals (188/145) are not substituted for summary counts. The shipping Release build without test hooks also passed. Local full `swift test` passed **900 tests in 133 suites** (`qa-swift-full.log`).

Parent inspected refreshed `04-se-667x375-right-handed.png` and `05-se-667x375-left-handed.png`: the outer stick rings and pause control are now wholly inside the image on both plates. These named SE-layout plates are 1408x792 rendered images, not physical-device screenshots. This bounded inspection does not establish whole-scene or human playability acceptance.

Artifacts: Debug `15345020596`, SHA-256 `fc3baad626756131f163997b6ebe6cb82083163ab6b20bfae4a4231022b0e7a5`; Release `15342914187`, SHA-256 `d224266bb33a3241923c6f2777e98da859d9b31a375accadb44b3b16e477785e`. Retained under `$JCODE_SCRATCH_DIR/ss-convergence-evidence/qa-{debug,release}-artifact`. Full `validate_prop_motion.py` image validation on the Debug `prop-motion-debug/manifest.json` returned `COMPARISON_EVIDENCE_VALID`, four runs, `imagesValidated: true` (`qa-motion-validation.log`). No metadata-only bypass was used.

Local simulator launch was already blocked twice in the earlier slice and was not retried here. No physical-device, aesthetic or release acceptance is claimed. This evidence is tied to the exact source head above, not the subsequent documentation-only commit. Independent review and the dependent specification stack remain adoption gates.
