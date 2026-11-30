# HUD view-coordinate QA and repair (#288, F-010)

November 30, 2026. Parent inspected native artifact15340433836 from successful run46334175199 at66179368. Both `04-se-667x375-right-handed.png` and `05-se-667x375-left-handed.png` clip the outer stick ring and right-side pause control. A green simulator matrix checking only abstract ControlLayout dimensions did not establish actual rendered coordinates.

`GameScene.configureHUD` uses a world-scaled HUDProjector (704-unit camera width) while attaching its root directly to the camera. Camera children already render in view-relative coordinates. The repair cancels the projector scale at `hud.root` and converts real UITouch locations through that same root before applying the inverse projector. It does not change camera world framing, ControlLayout, simulation or specification pin.

Native macOS SpriteKit coordinate experiment, three widths and two points per width:
- Before correction: four mismatches. At667pt, expected44 became27.9407. At844pt, expected44 became106.7014. The704pt control passed.
- With inverse HUD root scale: all six points within0.01pt, zero mismatches.
- This isolates the transform cause, not an iOS app execution result. Scratch files: `camera-hud-coordinate-regression.swift`, `hud-probe-red.log`, `hud-probe-green.log` in `ss-convergence-evidence`.

`AppTests/HUDViewCoordinateTests.swift` asserts actual SpriteKit-to-SKView positions of stick, dodge and pause against safe-area touch geometry across667/704/844pt, both handedness modes, and zero/asymmetric insets. It also preserves the704-unit world framing assertion. Native Debug `xcodebuild ... build-for-testing` passed (`qa-hud-build-retry.log`). Initial compile caught an ambiguous `.zero` overload, fixed with `CGPoint.zero`.

Hosted native execution and refreshed captures are still required. Local simulator launch was already blocked twice in the earlier slice and is not retried here. No physical-device, aesthetic or release acceptance is claimed.
