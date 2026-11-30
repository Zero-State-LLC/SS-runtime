---
title: Reserve rendered stroke clearance instead of trusting nominal HUD bounds
author: Daniel
date: 2026-11-30
branch: feat/approved-readability-decisions
id: l-c8158c59
scope: repo
status: active
src: agent
touches:
  - docs/handoff/NEXT.md
  - docs/review/d134-v1-hud-visibility-repair.md
  - App/HUDRenderer.swift
  - AppTests/UpgradeBadgePlacementTests.swift
  - AppTests/WholeScenePlateExportTests.swift
---

## Decided
- Keep the V1 repair confined to App/HUDRenderer.swift and reserve native SKShapeNode stroke clearance: a22-point reference panel rendered with bottom21.350006, intersecting both exposure meter top20.756996 and the original boss attack AABB at18.6134.
- Use reference height18 without shrinking the upgrade glyph. Keep the native matrix and original tick12795 boss-overlap assertions unchanged.
## Tried and ruled out
- Rectangle containment or nominal panel height alone did not establish separation. Hosted Release at ad53c026, run46502378726, failed both UpgradeBadgePlacementTests and WholeScenePlateExportTests/exportLegalRouteMilestones with actual144 passes/2 failures/0 skips. Local CoreSimulator launch stalls were separate and did not cause these executed native failures.
## Watch out
- AppTests/UpgradeBadgePlacementTests.swift and AppTests/WholeScenePlateExportTests.swift measure rendered AABBs. Passing these is geometry evidence, not independent image acceptance. Inspect the retained corrected-source capture before requesting visual review.
