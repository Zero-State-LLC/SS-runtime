---
title: Receipt ordering fixtures must control listing metadata
author: Daniel
date: 2026-11-30
branch: fix/receipt-timestamp-278
id: l-b8cb6264
scope: repo
status: active
src: agent
touches:
  - Sources/SurveillanceCore/Acceptance/ReceiptArchive.swift
  - Tests/SurveillanceCoreTests/ReceiptArchiveCompatibilityTests.swift
---

ReceiptArchive.listEntries sorts creation dates before raw UTF-8 filename bytes. The write clock does not control listing metadata. Issue #278 demonstrates that creationDate setters can succeed without establishing a tie on Linux. Use the internal creationDate listing closure for exact ties and distinct-date cases while retaining real directory enumeration, file reads and identity classification. Test canonically equivalent filenames against ReceiptArchive.precedes in memory and compare UTF-8 arrays, because Swift String equality hides normalization differences and filesystems can collapse the names. Do not relax the B,a,z expectation or substitute sleeps or creation-date mutation.
