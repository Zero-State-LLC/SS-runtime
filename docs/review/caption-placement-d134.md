# D-134 bounded caption placement

Authority: SS-specs PR122 at `ec9b35e3b8c9f8a7e61ae42a9c8351850a345589`, runtime #296 / T1065. This candidate changes caption placement only, not art, camera authority, collision, copy, timing, font size, class markers or touch geometry.

## Native diagnosis and repair

The original column at reference y112 intersected the upgrade badge, which the screenshots display as `<>`. It is not a manual aim control. The mapped informational column also extended outside the viewport at enlarged HUD settings. Actual SpriteKit label frames reproduced both issues. Initial native regression log: `d134-caption-red-execution.log` and matching xcresult in the local evidence directory.

The fix reserves the actual mapped badge bottom, clamps the caption right edge inside the safe viewport, and shifts the stack left if its lower rows would intersect the mirrored stick or dodge control. The renderer still uses the same right-aligned Menlo text, font size, 13-point row spacing, ordering, safety bar and colors. CaptionBoard still owns lifetimes and selection. No control moves or resizes.

`CaptionPlacementTests` renders the real HUD with three safety captions and a real upgrade badge. It requires all nodes to exist, verifies full glyph bounds stay within the viewport, rejects badge/control intersections, preserves copy and font size, verifies row separation and clears expired nodes through the real reuse path. Matrix: 704x326, 667x375 and 844x390, both handedness settings, every supported HUD scale, and zero/asymmetric safe-area insets, for 36 combinations. Font equality has a 0.000001 tolerance only for SpriteKit's observed Float storage conversion, not geometry tolerance.

The dedicated fresh iOS26.5 simulator run on November30 at06:51 UTC passed the 36-case caption matrix in1.693 seconds and the existing HUDViewCoordinateTests in20.596 seconds. Native App/test source is `39b5772b43297059dc6795d1d15ef253fb367ec9`, with caption implementation from39ebdbfa unchanged. Earlier combined runs had prop-census setup failures; a later shared-device run executed stale code and crashed on a deleted app resource container (#299). Those runs are not used as exact-source capture proof. The dedicated device is `B32D928D-7A1C-410F-A093-BFFB1368701B`; log/xcresult are `d134-isolated-native.*` in the task evidence directory.

## Matched-state before/after packet

The complete isolated native command passed all4 focused tests in537.272 seconds, zero failures/skips. Legal-route export itself passed in495.013 seconds, including Swift simulation replay for all3 profiles. The local packet independently decoded144 nonblank PNGs and validated3 replay identities, with no missing required milestone types. Manifest SHA256: `8729872b282fc60c4cc6b329b28e115e9bb44d31d94af68b5dee54a5eb919ba1`. Retained log SHA256: `c2e64cba309bba60a46224a6da7e1588130302fb9025889e629131609aaf4154`.

Full local packet: `delivery/d134-approved-decisions/legal-route-39b5772b-debug/`. Focused gallery: `delivery/d134-approved-decisions/caption-comparison/index.html`. Baseline remains `delivery/phase2-db4f0473/legal-route-7c118b31-release/`. Boss competent tick12795 retains digest `d663c6dd0736b9091d9d4cf88052ef14f19c0f7a9dd5a31f33213d771a3f743c`; dense competent tick5597 retains digest `0ac9891fc4259df6cc16700d2e05a47b1babf201385fab9d76c041fa0092f417`. Parent inspected both before/after scenes: captions clear the upgrade badge while retaining existing text and scene geometry.

Before native backing pixels are1408x652, after2112x978; both use704x326 logical points. Gallery CSS normalizes display width, not original image bytes. This is a placement comparison, not pixel-diff acceptance.

The existing hosted-only packet CLI correctly refused a local string run identifier. No fake numeric hosted run was invented. Local packaging instead reuses `validate_manifest`, revalidates copied file identities, fully verifies/decodes every PNG and records local simulator/source/log/xcresult provenance explicitly. The exact local packaging recipe is retained inside the packet. Source App/AppTests/Sources match39b5772b byte-for-byte by git diff. No owner visual admission, physical performance or human playability claim is made.
