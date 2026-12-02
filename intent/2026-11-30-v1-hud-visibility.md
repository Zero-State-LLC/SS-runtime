# Intent: bounded V1 HUD visibility repair

Author: Jcode for the owner
Date: 2026-11-30
Status: accepted
Acceptance: owner replied "yes approved" at2026-11-30T19:39:48.085Z to the proposed bounded HUD-layout repair keeping the upgrade badge clear of the boss ring and attack telegraph.

## Problem and authority

Independent supplemental PR298 review6117381457, exact reviewed source b82cdf19cf552f3a948470e2f325aa60dcf9a083, identifies pre-existing V1 badge occlusion in the original competent boss native before/after frames at tick12795. The caption-only repair did not resolve it. The owner approved the separate HUD-only repair scope proposed in docs/review/d134-visual-block-resolution.md and the conversation.

## Accepted outcome

- Reflow only the informational upgrade badge within the HUD so that the supplied boss ring and attack telegraph remain readable.
- Preserve the upgrade identity, glyph, accessibility copy, visibility lifecycle and informational scale behavior.
- Keep caption text and existing control geometry usable, including safe-area, handedness and HUD-scale variants. Do not move the world camera to accommodate the HUD.
- Produce real native boss/dense before/after evidence at the same replay states, with measured HUD/world bounds and explicit comparison limits.
- Run caption/control regression tests, full Swift tests and native app validation. Obtain a new independent visual check of the changed candidate.

## Constraints and non-goals

No simulation, camera, replay inputs, milestone timing, props, collision, asset bytes, roots, contract payloads, ruleset/content/arena/version identities or export hashes change. Preserve the original archives and36/100 BLOCK. V2 shipping/root/physical acceptance, mixed-style owner art admission, export NOT_QUALIFIED, physical/human playability and dependent-stack adoption/merge remain separately gated. The historicalb82 motion187/188 timeout/open issue292 is not repaired by this HUD change or by a later pass.

This authorizes implementation of the bounded runtime presentation repair, not art approval, source-root inference, issue closure, adoption or merge. Reference-canvas coordinates remain historical contract defaults if the App applies an explicit presentation reflow. Any product-contract change must be proposed separately in SS-specs rather than silently changing bundled authority.

## Evidence required before completion

Actual native summaries and exported images must be inspected. A moved rectangle or passing synthetic geometry test alone is not visual acceptance. Native evidence must retain source, viewport/density, tick, selected upgrade, camera and simulation provenance. Independent findings and owner gates remain separate from implementation-side validation.
