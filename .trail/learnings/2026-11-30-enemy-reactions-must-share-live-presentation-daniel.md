---
title: Enemy reactions must share live presentation coordinates
author: Daniel
date: 2026-11-30
branch: fix/camera-space-enemy-reactions
id: l-57d047fe
scope: repo
status: active
src: agent
touches:
  - App/GameSession.swift
  - Sources/SurveillanceCore/Presentation/ReactionClipTracker.swift
---

## Decided
- Project enemy one-shot directions at the event tick because the world-axis mapping selects east for world (10,10), while live camera-space facing selects north. Otherwise hurt and defeat visibly rotate a north-facing enemy east.
- Keep the original mapping as the default because legacy callers are world-space and must not be silently migrated.
## In the code:
- App/GameSession.swift supplies its Stage 1 projection switch to Sources/SurveillanceCore/Presentation/ReactionClipTracker.swift ingest. The selected occurrence is retained because later reprojection would lose event-time facing.
