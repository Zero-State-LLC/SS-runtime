---
title: Packet tests must bind each image and replay to its own capture
author: Daniel
date: 2026-11-30
branch: fix/convergence-native-evidence
id: l-1300e87b
scope: repo
status: active
src: agent
touches:
  - scripts/validate_legal_route.py
  - scripts/test_validate_legal_route.py
---

## Decided
- Bind each replay seed, digest and contiguous command tick sequence to its own run because a passing worker suite accepted mismatched seed identities.
- Bind four distinct image variants to each plate because pooling filenames globally accepts cross-plate reuse.
- Read image dimensions from backingPixels because filenames carry logical704x326 while actual native captures are1408x652.
## Tried and ruled out
- Trusting the worker's nineteen passing synthetic tests: parent inspection still found unbound seeds and rejected daily-seed captures. Replace the incomplete draft with independently targeted mutations and a real-packet run.
## In the code
- scripts/validate_legal_route.py validates exact per-run and per-plate identities, with explicit metadata/header-only limits.
- scripts/test_validate_legal_route.py uses daily seed9972847794717746389, legitimate duplicate eventTypes and per-plate backing dimensions.
