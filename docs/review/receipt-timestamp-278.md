# Receipt timestamp fixture repair (#278)

## Authority and scope

- Base runtime: `0668465d016f5b15f3d7be87e37967d437cd9586`.
- Pinned specs: `5d559319fc54ff5d42b468c2f1ab40cf5a23e38c`, receipt migration D-123 / T1061, RC-001–RC-008.
- Owner explicitly authorized repairing the nondeterministic timestamp fixture without weakening assertions. Issue #278 records the escalated test defect.
- No gameplay, assets, CI, schema, immutable v1 fixture, or specification changes.

## Diagnosis

The old equal-timestamp test wrote three files and called `setAttributes(.creationDate)` without reading back the dates. Listing sorts actual creation dates first, then UTF-8 filename bytes. Its injected `clock` only controls writes, not listing. Issue #278 records Linux accepting the setter without changing creation dates and 10 failures in 20 unchanged attempts.

This turn's native Swift 6.3.2 probe on macOS read back all three requested dates exactly (`1795910405.0`). The selected Docker `desktop-linux` context has an absent socket, but explicitly selecting `default` reaches Docker 29.9.2 on Linux/aarch64. The same standalone setter/readback probe on `swift:6.2-noble` reproduced three precondition mismatches without sleeps:

| File suffix | Requested epoch seconds | Actual creation date | Equal |
|---|---:|---:|---|
| z | 1795910405.0 | 1795999321.650634 | false |
| B | 1795910405.0 | 1795999321.668634 | false |
| a | 1795910405.0 | 1795999321.679634 | false |

The setter returned successfully. Image manifest digest: `sha256:576698469fd3cf95b2abdeb91a7571d3afcd91806c87283dd01d564803554c0f`, matching the issue's image. Probe source and logs are outside git at `/Users/appliedalchemylabs/.jcode/scratch/receipt-278/` (`precondition.swift`, `precondition.log`, `linux-precondition.log`). This reproduces the invalid setup, not a defect in production ordering.

## Design and coverage

The public `listEntries()` still reads `.creationDateKey` and delegates to an internal, nonescaping metadata closure. The common listing path retains real enumeration, hidden/non-JSON filtering, file reads, UTF-8 decoding and identity classification. Missing or throwing metadata still falls back to `.distantPast`. Public API, write clock, atomic writes and retention are unchanged.

The existing comparator is extracted verbatim into internal `precedes`: ascending date first, then raw UTF-8 bytes. This small pure predicate also permits testing canonically equivalent names without requiring a filesystem to store both spellings.

Coverage:

- Original exact `B,a,z` order and `run-20261129T000005Z-` UTC filename assertion remain unchanged. The listing closure supplies the same fixed date for every file and verifies every candidate is sampled exactly once.
- Distinct dates deliberately oppose lexical order. Missing and throwing metadata both sort oldest, with a UTF-8 tie between them. Hidden/non-JSON filtering, original bytes and v1/v2/unrecognized classification are exercised on actual files.
- Composed `é` and decomposed `e` + combining acute are asserted equal as Swift strings but different as UTF-8 bytes. Sorted outputs are compared as byte arrays in three input orders, with both comparator directions, irreflexivity and date priority checked.
- Existing historical v1 preservation, unsupported-write side effects and newest-50 retention tests are untouched.

## Graph provenance

The first `trail map` fell back to the ancestor home-directory graph. That result was rejected as repository context. `trail build . --no-gitignore --no-ignore` built this worktree's local graph, followed by local map/ask/skeleton and a successful `trail build --check`. The deterministic wiring graph is current, not an ancestor graft. No LLM meaning tier was built.

## Validation

- Native baseline `swift test --filter ReceiptArchiveCompatibilityTests`: 5 tests, 1 suite passed.
- Repaired `swift test --filter ReceiptArchiveCompatibilityTests`: 7 tests, 1 suite passed.
- `trail build --check`: local wiring graph in sync. `trail check --base 0668465`: no conflicts.
- Linux setter/readback probe reproduced all three invalid timestamp preconditions with no sleeps.
- Linux `swift test --scratch-path /build --filter ReceiptArchiveCompatibilityTests`: 7 tests, 1 suite passed (Testing 6.2.4, aarch64).
- Twenty Linux `--skip-build --filter ReceiptArchiveCompatibilityTests` repetitions: all 20 passed, 140 test executions, aggregate `FAILURES=0/20`. See `linux-repeat.log`; every attempt's exit is recorded. Native repetitions were cancelled while waiting for the full-suite SwiftPM lock, then replaced by these Linux repetitions.
- Full native `swift test` was attempted without filters and hit the 900-second command limit (exit 124). No assertion failure was logged before timeout, but this is **not a full-suite pass**. A bounded process sample shows Camera fairness evaluation and piloted-success fixture work, not receipt code. `full.log`, `full-sample.txt` and `sample-command.log` retain the incomplete evidence outside git. No tests were skipped or weakened to force completion.
- Broader Linux `--filter Receipt` run passed: 30 tests in 13 suites, 355.232 seconds. This does not replace the attempted full suite.
- Parent independently reran native `swift test --skip-build --filter ReceiptArchiveCompatibilityTests`: all seven tests passed. Evidence: `parent-focused.log`.

## Re-run the focused Linux checks

From this worktree, the build volume is isolated from the native `.build` directory:

```sh
docker --context default run --rm \
  -v "$PWD":/workspace:ro -v receipt-278-swift62-build:/build \
  -w /workspace swift:6.2-noble \
  swift test --scratch-path /build --filter ReceiptArchiveCompatibilityTests
```

Use `--skip-build` only after building the same source revision. The twenty-run log checks every exit status, not merely the last iteration.

Physical-device acceptance is not claimed. Independent parent review and integration remain required. No push, PR, or merge is authorized in this lane.
