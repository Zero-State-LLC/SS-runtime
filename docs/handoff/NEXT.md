# Receipt v2 and PR Reconciliation Handoff

Updated: 2026-11-28.

Runtime PR #235 (`fix/receipt-v2-contract`) reconciles `origin/main` (`#234`), pins to `SS-specs` PR #115 (`dc4c7ccc02294dd8c916ee59a0cf44dd1ad64311`), and folds in the four clean runtime fixes extracted from PR #236 without `.xcresult`/PNG bloat or live-`App/` byte-freeze locks:

1. **Strict v2 Receipts (`D-123` / `T1061` / `F-018`)**: New diagnostic writes emit `run-receipt-002` with `upgrade` recorded as `{ id, contractVersion: "upgrades-003" }` while preserving historical `run-receipt-001` archive recognition.
2. **Accepted Gate Census (`#257`)**: `GateRegistry` enumerates all 121 accepted gates at `dc4c7ccc02294dd8c916ee59a0cf44dd1ad64311` (`A-013A`, `D-022`..`D-024`, `E-021`, `F-018`).
3. **Spec-Parity Checkout Isolation (`#258`)**: `scripts/spec_parity.sh` uses a per-invocation `mktemp -d` checkout cleaned via `trap` and fetches from `Zero-State-LLC/SS-specs`.
4. **Canonical Hashing Acceleration**: `SHA256` uses `CryptoKit` on Apple platforms while retaining `portableHash` as a byte-parity oracle (`SHA256ParityTests`).
5. **Deterministic Socket Ordering (`#260`)**: `PresentationSnapshot.spawnSockets` sorts `enemySpawnSockets` keys by UTF-8 order (`PresentationSocketOrderingTests`).
