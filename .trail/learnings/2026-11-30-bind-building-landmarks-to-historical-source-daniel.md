---
title: Bind building landmarks to historical source bytes
author: Daniel
date: 2026-11-30
branch: fix/building-landmark-source-binding
id: l-64ca3624
scope: repo
status: active
src: agent
touches:
  - scripts/audit_building_registration.py
---

audit_building_registration.py landmarks [145,172], [60,120], [201,133] and 2px uncertainty were measured on SHA256 ce95b12fc9f3b3bde1c15d50f3f224d58bc53dffba4dfdcc4f7a3e4c41056616, 256x192, verified against retained docs/review/upright-environment/service-building-registration.json and the @1x PNG at 56bf0224fabcf69bc16abf73f19312bf7838e81a. Selecting the current 688x656 @4x source silently reattributes old fits to different bytes. Require exact hash and dimensions before fitting, fail when historical source is absent, and never scale or invent landmarks to make this diagnostic pass. --source permits explicit scratch recovery without restoring runtime assets. See defect #282 and docs/review/building-landmark-source-binding.md.
