# ADR-003: Injectable Application Support Storage and Deterministic Receipt Archive Ordering

- **Status:** Accepted (2026-11-28)
- **Context & Observed Problem:** `GhostStore`, `MedalStore`, `ReceiptStore`, and `ReleaseEvidenceStore` hardcoded `FileManager.default` `Application Support` URLs (`MedalStore` even derived its path from `GhostStore.directoryURL()`), forcing simulator tests to mutate shared container state and leaving `GhostStore` and `ReleaseEvidenceStore` untested. `MedalStore.record` also returned `merged.new` inside its `catch` block (reporting unpersisted medals as `NEW` on write failure) and skipped pruning stale daily files when 0 medals were earned. Finally, `ReceiptArchive.listEntries()` sorted solely by `.creationDateKey`, which is non-deterministic when two writes share sub-millisecond filesystem timestamp resolution.
- **Existing Constraints:** Preserve all existing 0-argument static store call sites, atomic file writes, 50-receipt retention (`RC-006`), and historical v1 byte preservation (`RC-005`, `RC-008`).
- **Alternatives Considered:**
  1. Protocol-oriented dependency-injection container passed through every SwiftUI view and `GameScene`. (Rejected: invasive boilerplate across unrelated call sites.)
  2. Centralized `AppStorage` directory resolver with defaulted `baseDirectory: URL? = nil` parameters on store APIs, fixed `MedalStore` error/pruning semantics, and deterministic `(creationDate, filename UTF-8)` tie-breaking in `ReceiptArchive`. (Selected: zero call-site bloat, full test isolation.)
- **Implications:** Deterministic archive ordering, honest error reporting on failed medal writes, automatic stale-seed cleanup, and isolated temp-directory unit tests.
- **Verification Requirements:** `ReceiptArchiveCompatibilityTests`, `FeelPassAppTests`, `TerminalReceiptTests`, and `PersistenceLifecycleTests`.
- **Revisit Conditions:** If cloud sync or multi-profile storage is ever specified post-vertical-slice.
