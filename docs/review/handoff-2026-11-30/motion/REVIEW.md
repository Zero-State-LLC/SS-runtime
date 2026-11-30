# D-104 / BP-009 live motion integration: verified comparison, not adoption

Final review: 2026-11-29 14:31 UTC.
Runtime PR277 head `41865474ea62b5cbc3a56dc46f5f8eb3cf128538`, exact-head CI `46269113573`, all five jobs SUCCESS.
Spec pin remains `5d559319fc54ff5d42b468c2f1ab40cf5a23e38c`.

## Delivered scope

Four Debug-only real GameScene runs use the existing touch controller, post-action observer, action playback, camera and HUD. Full/half movement magnitude is crossed with normal/Reduced Motion. Each starts at ordinary-command seed1 tick1500 digest `0da84d57869cf45436ba06cff8656d30c790e94ac67c8daf1e946c7935136bfe`. Route: retreat, stationary foreground hold, advance, stationary rear hold, reverse and exit. All runs complete, actual command continuations replay to their exact final digests, and capture leaves authoritative state unchanged.

Only four tracked files differ from baseline b423a8f: the new native test, its review document, Python artifact validator and validator tests. No production App/, core, art, contract, CI or settings changes. Production prop fading is NOT adopted.

## Exact native and local checks

- Native Debug: XCTest40 and Swift Testing144 pass. New live test executes in514.658seconds.
- Native Release: XCTest3 and Swift Testing138 pass, including the separate shipping Release build without test hooks. The new Debug-only test is not claimed as Release execution.
- Exact-head spec-parity, deterministic core/camera/receipt and device-sitting CI jobs pass. The device-sitting job is not physical-iPhone evidence.
- Independent full Python validation on the downloaded Debug motion directory returns `COMPARISON_EVIDENCE_VALID`, runs4, imagesValidated=true.
- All36 synthetic adversarial validator tests pass. They are checker tests, not native visual evidence.
- Both final Debug and Release existing shipping/static-comparison PNG sets byte-match their b423a8f baselines, including normal/Reduced Motion controls and restored images. No full-directory Debug/Release equality claim is made: the new motion subtree is deliberately Debug-only.
- Earlier complete current-package Linux Swift6.2 run executed889 tests/131suites with one known receipt creationDate precondition failure, issue278. No package/core/test-fixture changes followed and no assertion was weakened. Native exact-head Swift passes do not erase that Linux defect. Local audit5, architecture6, parity-isolation2 and pinned byte-parity checks passed.

## Observed live evidence

| Run | Display records | Paired capture sets | Final tick | Distinct delivered locomotion frames | Measured callback span |
|---|---:|---:|---:|---:|---:|
| full / normal |158|12|1644|32|91.127s|
| full / Reduced Motion |161|12|1646|30|92.667s|
| half / normal |275|12|1748|32|159.092s|
| half / Reduced Motion |284|12|1748|32|156.813s|

Total878 displayed candidate PNGs and48 sets of native/half/grayscale control/candidate/restored triples, or432 paired PNGs. All display/half files are352x163; native/grayscale are1408x652 on this Retina simulator. All restored variants byte-match their controls. Every parklet sequence is overlap, clear, overlap, clear. Signal mast7 also enters/exits selection at another portion of the route. Maximum simultaneous selection is1, so this does NOT establish multiple-overlapping-occluder behavior.

All four endpoints are `(778.5390625,576.27734375)`. Full normal final/replay digest is `86a53db080dded44bd1d089c4c7f5763fd21b136bf5757aab0916554ff35ee86`. Full Reduced Motion is `6e21d59aefc3a37aa98deb31a1f8c545513e42f3f41ae28da20f2d4e25e63944`. Both half runs are `6a050ea7b5fd907ed58eaf91b7107a070b62d664c62371a0a1ff6a0a0d2789e6`. Full Reduced Motion takes two additional actual ticks due to position-threshold observation/overshoot, not an altered baseline or assumed identical command stream. Python checks digest binding, while the native test executes the continuation replay.

## Direct visual review

Inspected all four transition contact sheets at their retained352x163 display scale, plus native opaque control and native-resolution grayscale candidate. The candidate exposes the Player body behind the parklet and returns the parklet to opaque when the Player clears it, then repeats that transition on reversal. Signal-mast opacity also changes where that prop is selected. This is an instantaneous0.35 comparison, not a tuned production transition. Enemy/Player overlap still occurs around the rear hold. HUD/world overlap and low-contrast environment/detail competition are not resolved by this experiment. It does not establish actor faction separation, source-root correctness or owner visual acceptance.

The per-frame PNG work makes these recordings very slow. Measured callback spans are reported honestly, not encoded as nominal60FPS. No device frame-time/performance claim follows from them.

## Failed attempts retained and repaired

1. Heads02d8ab0/d0022bd failed Xcode16.4 native compilation at inferred nested actor-isolation boundaries. f8589ef replaced only problematic nested map/filter/autoclosures with synchronous loops/guards, retaining every substantive assertion. No asynchronous observer hop or concurrency-check suppression was introduced. `d0022bd-failure.log` retains diagnostics.
2. f8589ef CI46265109874 passed native execution, but downloaded Debug motion images were absent. The independent validator failed closed. Filed issue281 before repairing. Existing exporters used a host export root while the new test used only its simulator temporary container. Final4186547 writes simulator evidence directly to the established host root with required throwing writes. The final downloaded artifact validates, so the export repair is verified on this head. Issue281 remains open pending integration, not silently closed.

## Reproduction and files

- `4186547-debug/` and `4186547-release/`: downloaded native artifacts, xcodebuild logs and xcresults.
- `4186547-debug/ss-whole-scene-plates/prop-motion-debug/manifest.json`: exact native motion evidence and four full seed1 replay records.
- `4186547-review/observed-summary.json` and `*-transitions.png`: measured transitions and four review contact sheets.
- `review_motion.py`: reproducible contact-sheet generator, reads real artifact records without synthesis.
- `swift-test.log`: retained Linux receipt-precondition failure.
- `export-defect.md`: issue281 reproduction.
- `../ss-motion-route-20261129-1233/`: independently repeated ordinary-command route feasibility and overshoot probes.

Run from runtime: `python3 -B scripts/validate_prop_motion.py /home/myslef/.jcode/scratch/ss-motion-validation/4186547-debug/ss-whole-scene-plates/prop-motion-debug`.
Prior-plate comparison: `../ss-visual-verification/validate_prop_comparison.py` with final and b423a8f directories for each configuration.

## Remaining gates

Production occlusion eligibility/transition policy, multiple simultaneous occluders, building/corner/edge transitions, restart/removal lifecycle, rack scale and semantic Meshy source-root decisions, visual owner acceptance, stacked review/draft/spec-main adoption gates remain open. Physical iPhone D-020/D-021 remain BLOCKED. No merges, acceptance overrides, source-root inventions, gameplay edits or Meshy credit spending occurred in this continuation.
