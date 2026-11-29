---
title: Capture readiness and ground roots need measured evidence
author: Daniel
date: 2026-11-29
branch: feat/environment-fidelity-pipeline
id: l-8c0d65c3
scope: repo
status: active
src: agent
touches:
  - App/Assets.xcassets/sf_environment_props.spriteatlas/env_prop_seismic_brace.png
  - App/Assets.xcassets/sf_environment_props.spriteatlas/env_prop_trolley_pole.png
  - AppTests/WholeScenePlateExportTests.swift
  - SPEC_BASELINE.md
  - Sources/SurveillanceCore/ContractVersions.swift
  - "Sources/SurveillanceCore/Resources/RuntimeAssets/env_prop_seismic_brace@4x.png"
  - "Sources/SurveillanceCore/Resources/RuntimeAssets/env_prop_trolley_pole@4x.png"
  - Sources/SurveillanceCore/Resources/SPEC_PIN.txt
  - Sources/SurveillanceCore/Resources/contracts/asset-catalog-001.json
  - "art/environment/candidates/env_prop_seismic_brace@4x.png"
---

## Decided
- Whole-scene capture setup must prove readiness before rendering. A bounded loop finishing is not success, and authoritative snapshot population is not viewport visibility.
- Preserve original orthographic scale when registering known procedural ground roots. Reject clipping instead of silently shrinking a sprite.
## Tried and ruled out
- The original legal route appeared obstructed but all 700 displacements were unblocked. Its steering used 1000 against PlayerCommand.axisMaximum 32767. The competent pilot reaches active M-A with three aware enemies and a friendly projectile at tick1500 using ordinary commands.
- The bike rack root cannot fit the existing anchor at unchanged scale. The scale-changing scratch candidate is not admitted.
## In the code:
- AppTests/WholeScenePlateExportTests.swift: steer, requireSetup, legalEncounterReady and snapshot population metadata.
- art/environment/render_all_props.py: fit_ortho_camera accepts explicit ground_root and rejects boundary violations.
- art/environment/check_prop_registration.py and test_environment_pipeline.py reproduce registration and exact asset hashes.
