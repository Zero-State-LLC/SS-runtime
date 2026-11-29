# D-104 / BP-009 live upright-prop comparison

## Authority and boundary

`benchmark-production.md` BP-009 and `acceptance.md` require moving entry/exit, reversal, stationary contact and Reduced Motion before a general occlusion policy can be selected. The earlier tick1500 still comparison does not meet that requirement. This extension remains an isolated **comparison**, not production opacity-policy adoption or owner visual acceptance.

Only test/evidence tooling changes. `GameScene`, `WorldRenderer`, authoritative simulation, contracts, art, collision, event timing and shipping settings remain unchanged. Existing test hooks in `GameScene` are `DEBUG`-only, so this additional live evidence is explicitly **Debug-only**. The Release shipping build and existing Release comparisons remain separate checks, not claimed execution of this test.

## Native experiment

`AppTests/PropOcclusionMotionTests.swift` first reproduces the ordinary-command seed1 competent-pilot state at tick1500 and requires digest `0da84d57869cf45436ba06cff8656d30c790e94ac67c8daf1e946c7935136bfe`. Each of four runs starts from that exact simulation value: full/half stick-command magnitude crossed with normal/Reduced Motion.

A visible `UIWindow` hosts the real `GameScene`. Input passes through the existing touch controller rather than overriding its session command fields during display updates. The test inverts the existing stick dead-zone and rotation only. Real display callbacks advance the game and SpriteKit actions. The existing post-action observer records every displayed observation, delivered texture path, clip, actual Player world position, camera position, projected Player/prop canvases, effective depth and per-prop original/candidate/restored alpha.

The bounded route retreats to the foreground, holds, advances behind the parklet, holds, then reverses and exits again. Position thresholds, not assumed tick labels, advance the phases. Terminal state, unexpected upgrade gate, missing phase, missing movement-frame variation, missing overlap/clear transitions, timeout or tick-budget exhaustion fail the test. The command log is replayed from the exact starting simulation and must reproduce the final digest. A full seed1 replay record, including the original prefix, is retained.

Every post-action observation retains a 352x163 candidate PNG with its actual display timestamp. Phase/selection transitions and periodic samples also retain native, half-scale and grayscale opaque control/candidate/restored triplets. Each triplet uses the same callback, camera and authoritative snapshot. Original alphas are restored for the opaque control, prior candidate state is reinstated, and the candidate classifier then recomputes every prop. Deselected props must regain their original alpha. Control/restored PNGs must byte-match, and a completely clear selection must produce candidate pixels identical to control. Capturing must not alter the state digest.

This is intentionally instrumentation-heavy. Callback spacing and per-frame PNG capture **are not** device frame-time or 60FPS evidence. Discrete captures may themselves slow the live loop. Display timestamps and actual simulation ticks are recorded rather than replaced with a nominal frame rate.

## Evidence and validation

The test exports a separate `ss-whole-scene-plates/prop-motion-debug/manifest.json` with schema `prop-occlusion-motion-001`, explicit Debug configuration and `COMPARISON_ONLY_NOT_ADOPTED` status. Simulator captures write directly to the established host `/tmp/ss-whole-scene-plates` artifact root, with required writes that throw on failure. On-device captures use the application's temporary directory. Issue #281 records why relying only on a simulator container lookup can lose evidence even when the test passes. It writes the success manifest only after all four runs pass. Existing whole-scene manifest and shipping PNG names are untouched. Debug/Release equality must be checked for their common existing plates, not falsely asserted for this Debug-only subtree.

Run `python3 scripts/test_validate_prop_motion.py` for synthetic negative fixtures. Run `python3 scripts/validate_prop_motion.py <downloaded prop-motion-debug directory>` on actual native artifacts. The independent validator checks projected overlap/depth selection, alpha restoration, transition/reversal/hold coverage, all four modes, frame/file metadata and paired pixels. Synthetic fixtures validate the checker only and cannot substitute for the native run.

Linux Swift frontend parsing is syntax-only. A native Debug build/run, downloaded manifests and images, validator output and direct visual inspection are required before claiming this experiment succeeded. Exact run/head and visual results belong in the final integration report and PR evidence, not inferred from an earlier run.

## Still open

Multiple overlapping occluders, building transitions, corner traversal, scene edges and restart/removal lifecycle are not covered by this straight-axis prop route. Actor faction separation, native visual quality, source-root semantics and production occlusion eligibility remain acceptance decisions. Fading is an instantaneous comparison parameter, not an adopted transition duration. The opaque shipping control remains visible. No asset movement, camera reframing, source-root invention or sprite shrinking conceals the original issue. Physical iPhone D-020/D-021 remain BLOCKED until tested on hardware.
