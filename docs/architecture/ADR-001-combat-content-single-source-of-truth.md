# ADR-001: Single Source of Truth for Elite and Boss Combat Parameters

- **Status:** Accepted (2026-11-28)
- **Context & Observed Problem:** `combat-content-010.json` authoritatively defines `elite.cycle`, `boss.transitionRecovery`, `boss.phases[]` (`observationTicks`, `speedRatio`, `contactRatio`, `orbitPreference`, `sequence`), `boss.attacks` (`safetyRationale`, `narrowTailoring`, `temporaryOrder`, `independentReview`), and `standardEnemies.*.first` special timers, yet `CombatContent.swift` ignored those blocks or left them unread while up to four Swift files (`BossSystem.swift`, `EnemySystem.swift`, `TelegraphProjection.swift`, `LethalWarning.swift`, `Simulation.swift`) hardcoded parallel copies. Additionally, `CombatContent.decode` did not validate required per-archetype ability blocks (`pulse`, `charge`, `shot` + 2-element `range`, `mine`), leaving runtime `!` force-unwraps in `EnemySystem.swift`.
- **Existing Constraints:** Pinned `combat-content-010.json` bytes and all `ss-rules-015` deterministic SHA-256 digests must remain 100% unchanged.
- **Alternatives Considered:**
  1. Keep Swift constants and add a parity unit test comparing Swift constants against JSON. (Rejected: preserves 4-way duplication and violates locality of change.)
  2. Parse and validate all elite, boss, and `first`-delay blocks once in `CombatContent.decode` into typed immutable structs consumed by simulation and presentation projectors. (Selected: lowest total complexity, eliminates parallel truth tables.)
- **Selected Approach & Rationale:** Decode `EliteCycleSpec`, `BossPhaseSpec`, `BossAttackSpecs`, and `StandardEnemyStats.firstSpecialDelay` in `CombatContent.swift` with strict `!JSONScalar.isBool` and key/range validation, plus per-archetype ability presence validation. Route `Simulation`, `EnemySystem`, `BossSystem`, `TelegraphProjection`, and `LethalWarning` through `state.content`.
- **Implications:** Zero gameplay, visual, or digest change; O(1) value-struct field reads; fail-closed rejection of malformed content JSON at load time instead of mid-run force-unwrap traps.
- **Verification Requirements:** `UpgradesContractParityTests`, `CombatContentFailClosedTests`, `ReplayMatrixTests`, `CompleteRunVectorTests`, and `DeviceSittingQA`.
- **Revisit Conditions:** If `SS-specs` introduces a schema-driven code generator for `combat-content-011+`.
