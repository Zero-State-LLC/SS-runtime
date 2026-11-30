---
title: Historical provenance tests need explicit shallow checkout inputs
author: Daniel
date: 2026-11-30
branch: fix/convergence-native-evidence
id: l-46035d99
scope: repo
status: active
src: agent
touches:
  - ".github/workflows/ci.yml"
  - scripts/test_runtime_audit_guards.py
  - scripts/test_building_registration_source_binding.py
---

## Decided
- Fetch exact historical commit 56bf0224fabcf69bc16abf73f19312bf7838e81a before running source-binding regressions in CI because actions/checkout defaults to a shallow clone without the measured original PNG. Otherwise the real historical-success test fails even though local full-history tests pass.
- Keep the real historical-byte test fail-closed because skipping or substituting a synthetic PNG would no longer verify retained provenance.
## In the code:
- .github/workflows/ci.yml spec-parity job runs scripts/test_building_registration_source_binding.py after the bounded fetch. scripts/test_runtime_audit_guards.py asserts this wiring without weakening its five original guards.
