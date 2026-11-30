---
title: Legal replay captures must preserve pilot timing and terminal lifecycle
author: Daniel
date: 2026-11-30
branch: fix/convergence-native-evidence
id: l-52a2cccb
scope: repo
status: active
src: agent
touches:
  - docs/handoff/NEXT.md
  - AppTests/WholeScenePlateExportTests.swift
  - Tests/SurveillanceCoreTests/PacingProbe/PacingProbe.swift
  - App/GameScene.swift
---

## Decided
- Mirror PacingProbe's perception history and advance pilot state on the upgrade-choice tick because using the same daily seed with immediate snapshots changed firstRun from the established tick19681 failure to tick18187 success.
- Run the existing terminal idle update before capturing a newly constructed paused GameScene because the run card is initialized by finishRunIfNeeded, not by initial scene presentation. Require nonempty real rows and unchanged authoritative digest, tick and commands.
## Tried and ruled out
- Seed-only fixture reuse still missed the failure milestone in hosted run46354876311. Its success screenshot also showed a title and buttons with an empty results panel despite passing native tests.
## In the code
- AppTests/WholeScenePlateExportTests.swift now matches the profile driver in Tests/SurveillanceCoreTests/PacingProbe/PacingProbe.swift.
- App/GameScene.swift update's terminal idle gate calls finishRunIfNeeded without stepping gameplay. Do not manufacture RunCard data in the exporter or claim static images establish human playability.
