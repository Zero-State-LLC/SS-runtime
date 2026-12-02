# D-104 BP-009 foreground-prop comparison

Date: 2026-11-29 UTC. Runtime PR #277, diagnostic code `6b38f10`, review-only final head `b423a8f`. Specification pin remains `5d559319fc54ff5d42b468c2f1ab40cf5a23e38c`. No merge or production opacity-policy adoption.

## Delivered

The test-only exporter now retains opaque shipping control, alpha0.35 candidate and restored control at the ordinary-command legal tick1500, in normal and Reduced Motion modes, each native/half/grayscale. It records actual projected sprite canvases, roots, effective depth and selection. The classifier is foreground depth plus projected canvas intersection, not a claim of pixel-perfect occlusion. World digest and exact restored shipping PNG bytes are asserted.

The first comparison revision `abd8d37` failed actual macOS compilation on ambiguous `.zero`. `6b38f10` fixes the point conversion using `CGPoint.zero`, without weakening assertions. `b423a8f` changes only the review document.

## Release observation

Run46240179383 Release job141274975054 passes all138 app tests, including export. Evidence retained under `6b38f10-release/`; executable checks in `validate_prop_comparison.py`, output in `6b38f10-release-comparison-validation.log`.

Only `environment-upright-9-env_prop_parklet` is selected. Parklet effective depth12.11069584 exceeds Player12.10572448. Native changed-pixel bounds are (573,210,788,386) in the1408x652 image. Native/half/grayscale controls and restorations are byte-identical in both motion modes. Every previous shipping and comparison PNG byte-matches the repaired `ee74db8` artifact.

Direct native, half-scale and grayscale inspection shows alpha0.35 reveals the Player body and complete ground ring while preserving faint parklet structure. This improves localization in this still, not moving-entry/exit behavior, overlapping-occluder lifecycle, faction separation or production acceptance. Original opaque control remains visible in the evidence.

## Root and contract evidence

The renderer consumes `civic-seam-arena-005` decoration dec09 root(869,555), corroborated by the native scene root(222.0315094,503.460022). Earlier inspection used `arena-presentation-001` root(872,548). Eight decoration positions differ between these pinned contracts. Neither contract nor authoritative arena content was changed to conceal the discrepancy.

The separate source probe at `../parklet-registration-probe/` reconstructs the shipped PNG exactly. No semantic contact-root marker exists in the GLB. Registering the origin or base center clips at unchanged scale. A near-front low-band witness is geometrically feasible at unchanged ortho scale3.9833629131 and passes a four-pixel guard, but is not an authored-root decision. No candidate was admitted and no Meshy credits were spent.

## Final-head validation

The diagnostic-code run46240179383 completed successfully in all five jobs. Downloaded Debug evidence passes the same comparison/restoration validator, and recursive byte comparison of the complete Debug/Release scene directories reports no differences. All prior shipping images remain unchanged.

Final pushed head `b423a8f19821ce0f2cd733931c61eb6128744fae` run46241898392 completed successfully in all five jobs. Debug Swift Testing passed144 tests and its XCTest suites passed39. Release Swift Testing passed138 tests and its XCTest suites passed3. Both app artifacts are retained under `b423a8f-debug/` and `b423a8f-release/`, with final run metadata in `b423a8f-ci.json`. Both comparison validators pass, all prior shipping PNGs byte-match `ee74db8`, and recursive comparison of the entire final Debug/Release scene directories reports no differences. Validation task332624p9f9 completed exit0 at08:55:46 UTC.

## Acceptance and merge boundary

Two known procedural prop-root repairs and capture-readiness repair are already independently verified at `ee74db8`; see `ee74db8-REVIEW.md`. This comparison adds no shipping renderer, asset, gameplay, event-timing, digest or collision changes. Palette agreement remains a measured signal, not visual acceptance. HUD silhouette overlap, dense viewport coverage, bike-rack registration and Meshy contact-root decisions remain open.

Physical iPhone D-020/D-021 60FPS verification remains BLOCKED. Automated device-sitting CI is not physical hardware evidence. Draft/approval gates, unresolved substantive reviews, specification-main reachability and stack integration rechecks remain required. No PR merges, issue closures, review resolutions or protection bypasses were performed.
