# D-134 Lane 1 and Lane 3 implementation-side inspection

Date: November 30, 2026, 07:53 UTC. Owner requested pickup of the open lanes at 07:48 UTC. Reviewed runtime `cef01167abb5e6b41a1dc2718d8098eec6c5d0aa` against PR286 base `5c51d844c0e22a88526434ad8ce30e710067b608`. Current documentation head `9e46d5c2` had no changes under App, AppTests, Sources, Tests, scripts or .github relative to the review pin. Authority is SS-specs `ec9b35e3b8c9f8a7e61ae42a9c8351850a345589` and runtime issues #294, #296, #297.

**This is the implementing parent's inspection, not independent approval or a merge verdict.** P retains the separately attributable Lane 2 review. No independent Lane 1 or Lane 3 verdict has been received.

## Lane 1: standards

No blocking documented-standard violation identified in the bounded changed code. HUD placement remains in HUDRenderer; CaptionBoard selection/expiry and controls are not rewritten. Mine warning containment uses the same fixed-point center test as authoritative damage. Test capture explicitly records staging, omissions and unknown roots. No refactoring or art modification is justified merely to satisfy a stylistic heuristic.

## Lane 1: specification and behavior

- `Sources/SurveillanceCore/World/LethalWarning.swift:59-75` uses mine radius without Player-body expansion for both armed and one-tick-imminent mines. Compare unchanged `Simulation+Combat.swift:508-524`: arm and lifetime are decremented before center containment. The warning's `lifeRemaining > 1` matches that expiry ordering.
- `Tests/SurveillanceCoreTests/LethalWarningTests.swift:164-178` covers distances41/42/43/55/56/57 for armRemaining0/1, compares next-tick integrity and emitted playerDamaged events, and does not replace the damage implementation with a second test formula.
- `App/HUDRenderer.swift:621-658` changes only caption anchoring. Empty input is guarded. Copy/class marker, font, row spacing and right alignment remain unchanged. `AppTests/CaptionPlacementTests.swift:10-55` tests actual glyph bounds, badge/stick/dodge/pause separation, safe-area containment, all36 supported matrix combinations and node removal after captions expire. It is a supported-matrix check, not proof for arbitrary unbounded strings or viewports.
- `AppTests/AuthoredPropComparisonTests.swift:16-24,69-93` requires all nine expected non-omitted upright families, captures current authored sizes and records unverified roots. Canvas containment is not an occlusion test, as the visual finding below demonstrates.
- The asset-catalog delta changes only specificationCommit. No art or App/Assets.xcassets files changed in this slice. No collision or actual damage changes are in the diff.

Fresh checks during this pickup:

1. `swift test --skip-build --filter LethalWarningTests`: Swift Testing executed16 tests in one suite, including both parameterized mine cases, zero failures. The preceding XCTest wrapper's zero count is not the test result. This reused the existing build, not a fresh full-suite build.
2. `bash scripts/spec_parity.sh`: every bundled contract and fixture byte-matches the exact accepted spec pin.
3. Both hosted Release bundles were downloaded and inspected separately: cef01167/run46370857469 and documentation-only9e46d5c2/run46373270406 each report145 tests passed, zero failures/skips. Each route packet fully decodes144 images, validates3 replay identities and contains all14 milestones. Manifest for both: `9e305ea2772cb378f6413e6a8f995f895da8e281df9244228ec6c0db754ec52b`. These are not a new independent review. Debug remained pending at07:52.

**Lane 1 result:** no blocking regression found in the bounded warning/caption implementation. Full hosted Debug and independent stack adoption remain open.

## Lane 3: original-image inspection

Inputs: original boss/dense before-after images in `delivery/d134-approved-decisions/caption-comparison/` and nine original prop images in `delivery/d134-approved-decisions/authored-prop-39b5772b/`. The before images are1408x652 and after images2112x978 with the same704x326-point viewport. They are not pixel-identical rendering configurations. No evidence images were modified.

### Caption placement

- Boss competent tick12795: the baseline caption crosses the upgrade badge. In the after image the same text is below the badge, separated from the dodge control. The Player is visible near the center and the attack cone remains visible.
- Dense competent tick5597: the after image shows the two safety-caption rows below the badge and above the dodge region, with the Player distinct near the center. This supports the bounded caption-placement repair, not whole-scene acceptance.
- **V1, medium visual follow-up, pre-existing:** in the boss before AND after image the opaque upgrade badge still covers part of the boss ring/attack area at upper right. Moving the caption does not fix that occlusion. This is not a new PR298 regression, and changing badge geometry/camera framing would be a separate repair scope. Do not close whole-scene readability on the strength of the caption fix.

### Authored comparisons

The nine-family manifest retains1000-permille authored scales and identifies only trolley pole/seismic brace as source-registered. All other roots remain unknown. A staged image cannot establish physical proportions, source grounding or legal traversal.

- **V2, medium evidence limitation:** `env_prop_newsbox-authored-native.png` has a foreground tree overlapping the lower newsbox and a pole crossing part of the staged Player silhouette. The image is fully framed but is not an unobstructed ground-contact/height comparison. The `crop.contains` assertions at AuthoredPropComparisonTests.swift:73-74 do not detect this. Preserve the image as evidence of current in-scene visibility; do not use it to close newsbox ground contact or claim all nine comparisons are unobstructed.
- Bus shelter, parklet, signal mast and street-tree views provide separated Player/target silhouettes for qualitative comparison. They still do not provide original Meshy roots or an owner-approved scale verdict.
- Bike-rack size is left unchanged. No41-percent candidate is adopted. Seismic-brace staging includes existing building-transparency behavior and is not ordinary traversal proof. These remain owner visual decisions, not automatic rejection or admission.

**Lane 3 result:** caption/badge text collision is visibly repaired in the supplied states. Whole-scene acceptance is withheld due to V1 and the existing human/physical gate. Newsbox ground-contact comparison remains inconclusive due to V2. Neither finding authorizes art, collision or gameplay changes.

## Next work order

Keep CI monitoring active and validate Debug artifacts on completion. Obtain a separate independent verdict before stack adoption. Preserve V1 and V2 in the visual decision packet. If a subsequent bounded repair is commissioned, treat badge/telegraph visibility and supplementary non-occluded prop comparison as separate work, retain these original images, and do not move props, change scale or infer roots to manufacture passing evidence. Export remains NOT_QUALIFIED.
