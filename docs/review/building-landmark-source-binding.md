# Building landmark source-binding repair

## Scope and authority

- Runtime PR #265, unresolved review comment `4725863698`.
- Defect #282, filed after searching all-state issues for `landmark source`,
  `registration`, and `building audit`.
- Accepted intent: `intent/2026-11-28-architectural-entropy-governance.md`,
  fail-closed validation without gameplay or contract changes.
- Base: `0668465d016f5b15f3d7be87e37967d437cd9586`.
- No assets, contracts, gameplay, CI, or historical measurement records changed.

## Reproduction and recovered source

The pre-repair command succeeded with `--output` directed exclusively to
`$JCODE_SCRATCH_DIR/building-source-binding/before.json`. It selected the current
688 × 656 `env_solid_07_service_yard_b@4x.png`, SHA-256
`0664dca5b0b021b52076d56a6629241ea41472a86a97316ec9fff84fd078a9a6`.
It nevertheless applied `[145,172]`, `[60,120]`, `[201,133]` and 2-pixel
uncertainty, reporting scale `1.9701645130550727` and RMS error
`60.76075143872341`. These are unchanged historical results attributed to
unrelated image bytes, not new measurements of that source.

Retained evidence is
`docs/review/upright-environment/service-building-registration.json`.
Its source SHA-256 is
`ce95b12fc9f3b3bde1c15d50f3f224d58bc53dffba4dfdcc4f7a3e4c41056616`.
The exact original PNG was recovered **only into scratch**, using:

```sh
git show 56bf0224fabcf69bc16abf73f19312bf7838e81a:Sources/SurveillanceCore/Resources/RuntimeAssets/env_solid_07_service_yard_b@1x.png > "$JCODE_SCRATCH_DIR/building-source-binding/historical.png"
shasum -a 256 "$JCODE_SCRATCH_DIR/building-source-binding/historical.png"
sips -g pixelWidth -g pixelHeight "$JCODE_SCRATCH_DIR/building-source-binding/historical.png"
```

The recovered bytes match that retained hash exactly. Dimensions are 256 × 192.
No landmark was invented, rescaled, or accepted as art.

## Repair semantics

The default is exclusively the historical `@1x` path. There is no existence-based
fallback to `@4x`. A `--source` argument permits an explicitly recovered historical
PNG outside the asset tree. Both the PNG IHDR dimensions and SHA-256 must match
the historical measurement binding before any fit or report write. Missing,
malformed, differently sized, or same-sized/different-byte sources exit nonzero.
A rejected run does not touch an existing output or create a new one.

The hash is computed from the same single byte read that supplies dimensions.
The report adds `sourceDimensionsPixels`; with the exact historical source, all
other report fields match retained evidence. The current default invocation is
expected to fail because the measured source is no longer in the runtime asset
tree. This does not block or reject current art as art. It rejects unsupported
measurement claims. No automatic history extraction or remeasurement occurs.

## Validation and handoff

```sh
python3 -B scripts/test_building_registration_source_binding.py
python3 -B scripts/test_runtime_audit_guards.py
python3 -B scripts/test_architecture_governance.py
swift test
```

The focused suite tests the actual 688 × 656 asset rejection, missing-source
output preservation, no default fallback, a valid synthetic same-dimension PNG
with different bytes, malformed PNG rejection, and exact historical success.
Historical success additionally checks the complete retained report and tests
independent dimension rejection even when the digest matches. Historical bytes
are read from the pinned commit during this local test, not added as fixtures.
Missing git history fails the test visibly rather than skipping it.

Results: focused 6/6 (including final rerun), runtime audit guards 5/5,
architectural guards 6/6. `swift test` built successfully in 443.85 seconds,
then exceeded the 600-second command budget during execution (exit 124).
The captured log has no reported test failure, but the full suite did **not**
complete and is not claimed passing. Log:
`$JCODE_SCRATCH_DIR/building-source-binding/swift-test.log`.

`trail build . --no-gitignore --no-ignore` rebuilt the local graph successfully.
`trail check . --base 0668465d016f5b15f3d7be87e37967d437cd9586`
completed with exit 0 and no conflicts. Its two lexical bike-rack hints were
unrelated to source binding and were not used as authority. `git diff --cached
--check` passed. Only the three named repair files and the source-binding trail
learning are staged. The generated local `.trail/cache/` remains untracked.

Parent owns integration, independent verification, and a completed full-suite
run. No push, PR, or merge is part of this work order.
