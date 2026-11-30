# Receipt archive QA, November 30, 2026

Five new real-file tests cover malformed/non-string/nested identities, filtering before reading invalid bytes, invalid UTF-8 fail-closed listing without rewriting files, unverified recognition with exact whitespace preservation, and 100 files created in reverse order with explicitly controlled equal dates.

Parent independently ran `swift test --filter 'ReceiptArchiveQATests|ReceiptArchiveCompatibilityTests'`: **12 tests in two suites passed**, including the seven unchanged compatibility tests. No production archive behavior changed.

A cheaper Claude Haiku 4.5 worker supplied candidates. Parent removed duplicate comparator/date coverage and fixed draft assumptions before integration: uppercase-extension names must not alias a lowercase file on case-insensitive storage, and newly created files do not necessarily share a missing/equal creation date. The 100-file test now uses the existing metadata seam and checks every filename was observed once. This avoids reintroducing the #278 fixture flaw.

Minimal recognized identity fixtures are intentionally `currentUnverified` or `historicalUnverified`, not validated receipts. No new archive defect or product policy is claimed.
