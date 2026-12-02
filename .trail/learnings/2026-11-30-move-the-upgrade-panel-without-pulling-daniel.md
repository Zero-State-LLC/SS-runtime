---
title: Move the upgrade panel without pulling reviewed captions into boss cues
author: Daniel
date: 2026-11-30
branch: feat/approved-readability-decisions
id: l-b47611bf
scope: repo
status: active
src: agent
touches:
  - App/HUDRenderer.swift
  - AppTests/WholeScenePlateExportTests.swift
  - Sources/SurveillanceCore/Presentation/HUDLayout.swift
---

## Decided
- Reflow the V1 upgrade panel in App/HUDRenderer.swift only. Keep Sources/SurveillanceCore/Presentation/HUDLayout.swift and all bundled contract coordinates unchanged, because the owner approved presentation repair rather than product-contract changes.
- Preserve the legacy badge-based caption floor in drawCaptions when moving the badge upward. Using the compact panel bottom would move previously reviewed text into the vacated boss world-cue area.
## Watch out
- HUD rectangle containment does not prove boss visibility. AppTests/WholeScenePlateExportTests.swift measures actual native badge/glyph versus ring and telegraph bounds at original competent boss tick12795, alongside original images and replay identity. Keep independent visual and owner gates separate.
