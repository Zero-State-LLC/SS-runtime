# D-134 independent visual block resolution

Started November 30, 2026, 10:20 UTC at owner request. Baseline: PR298 `f1deed3b50ccf002d02981b184af7e57b7104b71`, native capture source `39b5772b43297059dc6795d1d15ef253fb367ec9`. This is implementation follow-through, not an independent approval.

## Preserve the original verdict

`d134-lane3-kerningcop-shipping-sprites.md` remains **36/100 BLOCK**, with its original review scope and observations intact. A supplemental review must be appended separately. Passing CI does not resolve a visual finding.

## What needs resolution

| Finding | Evidence and classification | Next action | What would close it |
| --- | --- | --- | --- |
| Mixed camera/material/style | Independent inspection of 13 shipping sprite files. Painted isometric props, CAD-like props and flat graphic/floor assets do not share one presentation language. These are existing assets, not new art in PR298. | Independently inspect their actual rendering in the original scene packet. Separate upright and ground-plane classes. Record per-family findings rather than turning the overall score into a blanket resize order. | Specific owner-approved art direction and separately reviewed asset changes if needed. Neither tests nor delivery closes this. |
| Player-relative scale and captions were unreviewed | Reviewer did not have the original archives on the Windows review host. The archives exist and were previously delivered through Buzz. | Directly notify a reachable reviewer, provide authenticated retrieval and require host-local hash receipt before the verdict. | Reviewer actually reads the original images and returns image/state-specific findings. Receipt alone is not approval. |
| Generic pivot/contact comparison | Lowest opaque pixel includes shadows and padding. A uniform `(0.5, 0.125)` anchor is not an original Meshy root. Ground-plane tiles are not standing props. | Keep the original reviewer observation, but do not treat it as a measured source-root defect or use it to modify pivots. | Original source/root measurements or an explicitly approved source correction. Unknown roots remain unknown. |
| V1: badge obscures boss ring/attack area | Present in both original boss before/after frames, tick12795. Caption overlap repair did not fix badge occlusion. | Retain both originals and request a separate bounded HUD/camera decision. Do not quietly reposition the badge in this evidence follow-through. | Accepted repair scope, native before/after evidence, control/caption regressions and independent visual check. |
| V2: newsbox comparison is obstructed | Foreground tree overlaps the lower newsbox; pole crosses the staged Player. Canvas containment cannot establish unobstructed visibility. | Add a reversible, explicitly non-shipping diagnostic alongside the unmodified shipping control. Hide only recorded overlapping foreground upright nodes, retain identical target/Player geometry and simulation, then restore exact control PNG bytes. | Diagnostic may expose relative size for review. It does **not** fix shipping occlusion, establish original roots or supply legal gameplay acceptance. |

## Reviewer routing

At10:20, `buzz users get --name kerningcop` returned no identity. This establishes only that kerningcop was not discoverable through that lookup, not that the reviewer does not exist. The previous general-channel archive post did not establish a reachable reviewer or host receipt.

At10:21, Galadriel was explicitly mentioned by pubkey in reply `35b23b33ade95d1684fdd9e2defddee481fb176639b005d16cd13f2286d48eff` to archive post `557fb7dc3ebe428542d260d3cf41c72b2d05c3abbc2af22b4bf74892639c61a5`. Relay acceptance and the mention were confirmed. The request requires a claim or explicit unavailable response, actual host-local download hashes, and a supplemental verdict. It does not claim receipt or approval.

### Cross-machine retrieval

Run using the reviewer's existing Buzz authentication. Do not put credentials in scripts or chat.

```sh
buzz media get ad92dba0b5b8b2995d41837d8ed52cfafeba0129c8bf60407b56661ee981c445.zip -o authored.zip
buzz media get 6ceab33dec2ae13911e7b93888b79e873ae0d65ed362cc8492390bf9253b1a25.zip -o captions.zip
```

Expected archive SHA256 values are the filenames before `.zip`. On Windows use `Get-FileHash authored.zip -Algorithm SHA256` and `Get-FileHash captions.zip -Algorithm SHA256`. On macOS use `shasum -a 256 authored.zip captions.zip`. Extract into separate fresh directories and open each `index.html`. If retrieval fails, report the exact error without credentials. Do not substitute sprite sheets for the missing scene packet.

## Evidence-only implementation

`AppTests/AuthoredPropComparisonTests.swift` retains the original nine-family export. For the newsbox it also writes `supplemental-newsbox/` containing shipping control, foreground-hidden diagnostic, restored control and a manifest. The diagnostic is explicitly labeled `DIAGNOSTIC_ONLY_FOREGROUND_HIDDEN_NOT_SHIPPING_OR_ACCEPTANCE`. Its manifest enumerates every hidden foreground node, original visibility/alpha, projected bounds/depth, target/Player geometry, authored size, world/staged coordinates, PNG hashes and before/after simulation digests.

The test requires actual pixel change, exact restored control bytes, unchanged target/Player geometry and unchanged simulation digest. Only test code changes. No asset, runtime rendering, collision, placement, scale, gameplay or expected catalog hash changes are authorized or included.

## Validation and delivery

Native Debug capture passed **1 test / 1 suite in19.812s**, zero failures/skips, on dedicated simulator `B32D928D-7A1C-410F-A093-BFFB1368701B`. Actual xcresult summary confirms the selected test ran; the preceding XCTest wrapper's zero is not the Swift Testing count. Capture source is `04f4b356bb2e51a96bde73ab50eed044a9b154b8`, test-file SHA256 `10ce384bc7793da6a3ae6745a393067b16314c9d1f606336790623933ad865cb`.

All three diagnostic PNGs fully decoded at2112x978 and matched their manifest hashes. The only hidden nodes are `environment-upright-2-env_prop_street_tree` and `environment-upright-5-env_prop_trolley_pole`. Restored control bytes equal the original. All nine new family-control PNGs are byte-identical to the original source39b5772b packet. Native assertions prove unchanged target/Player geometry and simulation digest. Implementation-side image inspection confirms the diagnostic exposes the newsbox base and the Player without the tree/pole. It does not measure a source root or approve apparent proportions. Both target and Player projected canvases are64 points tall; canvas height is not opaque body height or a physical dimension.

Diagnostic manifest SHA256: `34468f1a39d75151674307d10ed642e271e4d39b95769d7db15357859851f409`. Archive SHA256: `bda545dd514e873e507cd8daad09075c4474055603044c4ee2605c0dc7cf0251` (8,337,540 bytes). [Download the supplemental diagnostic](https://zer0state.communities.buzz.xyz/media/bda545dd514e873e507cd8daad09075c4474055603044c4ee2605c0dc7cf0251.zip), or use `buzz media get bda545dd514e873e507cd8daad09075c4474055603044c4ee2605c0dc7cf0251.zip -o newsbox-diagnostic.zip`. Local ZIP integrity, normal/optimized Python full-image validation, and authenticated relay round-trip byte equality passed. These prove local packet delivery mechanics, not receipt on an independent review host.

Local evidence: `delivery/d134-review-resolution/newsbox-debug.xcresult`, `newsbox-debug.log`, and `authored-prop-supplement/`. The ZIP contains the original native diagnostic images, manifest, exact source provenance, a portable `index.html` with conspicuous diagnostic labels, and an optional Python/Pillow validator.

Full Swift suite passed **901 tests in133 suites in572.129s**, exit0. Exact specification parity also passed against `ec9b35e3b8c9f8a7e61ae42a9c8351850a345589`. Earlier `f1deed3b` CI is complete with Debug188/Release145, zero failed/skipped, but does not validate the new test code. New full native/hosted success is not claimed. Review thread and Galadriel presence lookup at10:33 returned no new claim/receipt; an empty presence result is not proof of offline status.

## Remaining gates

Independent supplemental review, owner art/visual admission, source-root provenance, physical-device/human playability, export `NOT_QUALIFIED` and dependent-stack adoption/merge remain open. No41-percent bike-rack scale is adopted. No overall score is raised by implementation-side evidence work.
