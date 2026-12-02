# D-134 authored-scale prop comparisons

Authority: SS-specs `ec9b35e3b8c9f8a7e61ae42a9c8351850a345589`, T1066 / runtime #297. Native test source: `39b5772b` on dependent PR298. No authored asset, size, placement, collision or source root changed.

## Capture and validation

`AuthoredPropComparisonTests.exportUnchangedAuthoredPropsBesidePlayer()` passed on November 30, 2026 at approximately 06:51 UTC in 19.962 seconds on the dedicated iOS26.5 simulator `B32D928D-7A1C-410F-A093-BFFB1368701B`. The initial shared-device runs are not used: #299 records stale installed test code and a deleted app resource container. The isolated run executes the updated exact nine-family census.

The test stages only Player position beside each existing prop, renders the shipping scene, requires both full sprite canvases inside the actual camera viewport, and verifies simulation digest stability during rendering. The renderer's upright classification and `ArenaPresentation.omittedDecorationIds` govern the census. Contract omissions `dec-12` and `dec-16` are recorded, not silently rendered or counted as missing. All nine required non-omitted authored families are mandatory.

Nine PNGs were independently decoded, checked nonblank, and matched to every manifest SHA256 and dimension. Scene viewport: 704x326 points. Actual local native pixel dimensions: 2112x978. Every authored placement scale remains 1000 permille. Manifest SHA256: `efc1eedc425f767817d80b8c82d77c6076b9279e4f6f92978fc346dc61c3a7c2`.

Local packet and gallery: `~/ss-convergence/delivery/d134-approved-decisions/authored-prop-39b5772b/index.html`. Manifest includes staged Player position, world placement, unchanged authored scale, sprite size/scale, actual transformed canvas and anchor, state digest, image identity and root-status limitation.

## Specific visual decision, not automatic admission

Parent inspected the bike-rack and seismic-brace frames. Both show the Player and target prop fully framed. The bike rack remains at its existing size; no 41-percent candidate is adopted. Brace staging invokes the existing building-transparency presentation, so that frame must not be interpreted as a legal traversal demonstration.

Trolley pole and seismic brace have existing source registration. The other seven props, including the bike rack, remain `not-source-verified-do-not-infer-from-anchor`. Sprite canvas bounds and display anchors are not Meshy ground-contact measurements. Owner review should assess proportions/visibility separately from source-root provenance. This packet is explicitly staged, not legal-route evidence, art admission, human playability or physical-device performance.

## Reproduce

Generate the normal Xcode project and use the repository's native simulator test invocation with `-only-testing:SSRuntimeTests/AuthoredPropComparisonTests`, `ENABLE_TESTABILITY=YES` and `SS_RENDERER_TEST_CONDITIONS=SS_RENDERER_TEST_SUPPORT`. Use a dedicated simulator installation. The test writes `tmp/ss-whole-scene-plates/authored-prop-comparison/` inside that app's data container. Do not select an empty test filter or reuse a stale container as evidence. Current CI also collects that container directory, but hosted artifact availability must be checked separately.
