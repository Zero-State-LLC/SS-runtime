# D-134 bounded caption placement

Authority: SS-specs PR122 at `ec9b35e3b8c9f8a7e61ae42a9c8351850a345589`, runtime #296 / T1065. This candidate changes caption placement only, not art, camera authority, collision, copy, timing, font size, class markers or touch geometry.

## Native diagnosis and repair

The original column at reference y112 intersected the upgrade badge, which the screenshots display as `<>`. It is not a manual aim control. The mapped informational column also extended outside the viewport at enlarged HUD settings. Actual SpriteKit label frames reproduced both issues. Initial native regression log: `d134-caption-red-execution.log` and matching xcresult in the local evidence directory.

The fix reserves the actual mapped badge bottom, clamps the caption right edge inside the safe viewport, and shifts the stack left if its lower rows would intersect the mirrored stick or dodge control. The renderer still uses the same right-aligned Menlo text, font size, 13-point row spacing, ordering, safety bar and colors. CaptionBoard still owns lifetimes and selection. No control moves or resizes.

`CaptionPlacementTests` renders the real HUD with three safety captions and a real upgrade badge. It requires all nodes to exist, verifies full glyph bounds stay within the viewport, rejects badge/control intersections, preserves copy and font size, verifies row separation and clears expired nodes through the real reuse path. Matrix: 704x326, 667x375 and 844x390, both handedness settings and every supported HUD scale. Added asymmetric safe-area cases are being run. Font equality has a 0.000001 tolerance only for SpriteKit's observed Float storage conversion, not geometry tolerance.

The initial repaired 18-case matrix passed natively. Existing HUDViewCoordinateTests passed natively, proving control drawing still agrees with touch coordinates. A separate new prop-comparison census failed because it initially included a ground-plane rail decoration, so that combined run is not presented as wholly passing. The census has been restricted to the renderer's explicit upright classification, and the expanded native run is in progress.

Prior baseline images remain under `delivery/phase2-db4f0473/legal-route-7c118b31-release/`. New native source-bound before/after evidence is being collected separately. No owner visual admission, physical performance or human playability claim is made by these geometry tests.
