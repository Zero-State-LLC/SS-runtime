# ADR-006: Machine-Enforceable Architecture Governance Gates in CI

- **Status:** Accepted (2026-11-28)
- **Context & Observed Problem:** Architectural invariants in `AGENTS.md` (no UIKit/SpriteKit/AVFoundation/wall-clock/random in `SurveillanceCore`, single-source spec pins, no cross-target `Tests/` compilation, no unguarded Release benchmark art, no leaked `NotificationCenter` observer tokens) relied primarily on human/agent discipline rather than automated CI checks.
- **Existing Constraints:** `SS-specs/AGENTS.md` prohibits adding new GitHub Actions workflow files without owner approval; guards must run fast in the existing `spec-parity` job of `.github/workflows/ci.yml` using standard library Python.
- **Alternatives Considered:**
  1. Add third-party SwiftLint / SwiftSyntax SwiftPM plugins. (Rejected: adds external network/build dependencies and slows cold CI builds.)
  2. Add a zero-dependency `unittest` suite `scripts/test_architecture_governance.py` invoked in `.github/workflows/ci.yml` (`spec-parity` job) alongside `test_runtime_audit_guards.py`. (Selected: sub-50ms execution, zero external dependencies, matches established `audit-regression-ci.md` pattern.)
- **Implications:** Architectural regressions fail fast (<30s) in `CI/spec-parity` on every pull request and `main` push.
- **Verification Requirements:** Local `python3 -B scripts/test_architecture_governance.py` (including negative mutation self-tests) and remote `CI/spec-parity` execution.
- **Revisit Conditions:** If Swift AST macro/plugin tooling becomes built-in to the standard toolchain with zero dependency overhead.
