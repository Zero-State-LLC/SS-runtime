# Receipt ordering defect escalation

- **Issue:** Zero-State-LLC/SS-runtime#278, open. URL: https://github.com/Zero-State-LLC/SS-runtime/issues/278
- **Revision:** `7ddb43207161905c57a80b07636fd2fd8c8859d7`, checkout `/home/myslef/.gemini/antigravity/scratch/SS-runtime-arch`.
- **Diagnosis:** `ReceiptArchiveCompatibilityTests.swift:126` calls `setAttributes([.creationDate: fixedDate], ...)` but never verifies equal creation timestamps. On this Swift 6.2 Linux container the setter returns successfully without applying the date. `ReceiptArchive.swift:98-113` correctly compares actual creation dates before the UTF-8 filename tie-break, so the test is not reliably exercising a tie. Injected `clock` affects `store`, not `listEntries`. This is a platform-dependent test-precondition defect, not demonstrated production comparator breakage. No macOS/device claim.
- **Reproduction:** unchanged focused test repeated 20 times: **10 failures, 10 passes**. Attempts 10/12/13 reproduce original B,z,a, other failures show z,B,a. Full unchanged rerun: **889 tests, 131 suites, one issue**, same assertion, z,B,a, exit 1, 122.391 seconds. Original full log was B,z,a and one issue.
- **Read-back proof:** standalone scratch-only Foundation probe requested epoch `1795910405.0`; actual `.creationDateKey` values were z=`1795934057.341931`, B=`1795934057.391931`, a=`1795934057.451931`. All differed from requested date. Probe pauses 50 ms between files to make unequal dates obvious. Upstream corroboration: swiftlang/swift-foundation#1906.

## Exact unchanged test command
```sh
docker run --rm \
  -v /home/myslef/.gemini/antigravity/scratch/SS-runtime-arch:/workspace:ro \
  -v ss-runtime-swift-62-visual-verification:/build \
  -w /workspace swift:6.2-noble \
  swift test --scratch-path /build --skip-build \
  --filter sameTimestampReceiptsFormatUTCAndTieBreakByCanonicalUTF8Filename
```
Repeat to observe intermittency. Omit `--filter` and its argument for full suite. Image digest: `sha256:576698469fd3cf95b2abdeb91a7571d3afcd91806c87283dd01d564803554c0f`, x86_64 Linux, Testing Library 6.2.4.

## Evidence files
- Original: `/tmp/jcode-bg-tasks/766148szol.output`.
- Focused repeat: `/home/myslef/.jcode/scratch/ss-receipt-repeat.log`.
- Full rerun: `/home/myslef/.jcode/scratch/ss-receipt-full-retest.log`.
- Probe: `/home/myslef/.jcode/scratch/ss-receipt-timestamp-probe.swift`; output `/tmp/jcode-bg-tasks/056237d8rb.output`.
- Issue body: `/home/myslef/.jcode/scratch/ss-receipt-issue-body.md`.

Read AGENTS.md and AGENT-GOTCHAS.md, refreshed/read team context, checked all current open/closed issue titles and targeted searches. Existing #233 is unrelated schema compatibility. Filed #278 and added full-suite result comment. No code, test, fixture, CI, gameplay, or product-authority changes. Existing untracked `.trail/.gitignore` remains untouched. No commit needed because only requested scratch evidence and external defect were created. Preserve expected UTF-8 order and obtain an authorized deterministic test-precondition resolution, do not weaken assertions or patch production ordering to force green.
