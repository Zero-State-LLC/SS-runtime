# D-134 lane 3 visual verdict (kerningcop)

Repo: Zero-State-LLC/SS-runtime PR 298 (draft)
Live head reviewed against: 9e46d5c275bca39632d61fe40505062949d2e8de
Specs PR 122 ec9b35e3: out of lane (validate FAIL ignored)
Lane 2 export tooling (cef01167): not re-reviewed
Reviewer: kerningcop — read-only vision + on-disk alpha/bbox. No GitHub writes.

## Score

36 / 100
BLOCK

Sprites on disk are identifiable street furniture, not blank files. They do not form one camera, one material language, or one player-relative scale. Ground contact vs the implied (0.5, 0.125) pivot is off on most sheets. The required player+prop comparison packet is absent, so player-scale cells stay BLOCK. Bike rack is not recommended at 41% scale.

## Method

- Vision on all 13 PNGs under C:/Users/Myslef/hermes-data/harness/workspace/evidence/ss-d134-assets/
- Alpha occupancy, bbox, pad, and contact-from-bottom vs canvas (opaque a>8)
- SHA256 matched MANIFEST.json for every file
- Did not treat shipping sprites as the missing 2112x978 packet
- Did not infer Meshy roots from sprite anchors or drop-shadow blobs

Contact metric: fraction of canvas height from the bottom edge to the lowest opaque pixel. Contract implied: pivot (0.5, 0.125) so feet should sit near 12.5% up, x centered.

## Per file

env_prop_barricade@4x.png (512x192, 1141 B, sha256 fa6e829d…)
- Flat 2D hazard bar (gold/black diagonals + gray rail + two posts). Not empty: 51.0% opaque.
- Front-ortho, hard cartoon outline. Contact 7.0% from bottom (pad_b 13px). x ~0.50.
- Reads ~1.0–1.2 m vs a 1.8 m player if treated as a Jersey-style street barricade; unverified without player frame.
- Difference: placeholder graphic, not the painted/isometric street set.

env_prop_bike_rack@4x.png (384x192, 29347 B, sha256 9ca3016a…)
- Three inverted-U loops on a slab, untextured light-gray CAD, soft ground blob.
- Occupancy 25.2%. Contact 4.4% (pad_b 8px) — feet sit well below 0.125. x 0.50. Side pad 80px each.
- Real U-racks are ~0.8–1.0 m. Naïve px compare to hydrant/shelter on this sheet is noisy; player-relative scale is unverified.
- Do not recommend 41% scale. 41% would undershoot a waist-height rack if the current loops are already in the 0.8–1.2 m class, and this lane has no player overlay to justify any scale number.
- Difference: CAD-gray, not SF street material; extra side pad; contact too low.

env_prop_bus_shelter@4x.png (640x384, 120641 B, sha256 de32eaac…)
- Painted isometric shelter: barrel roof, bench, map box, teal-gray metal. Occupancy 29.4%.
- Contact 2.2% (pad_b 8px). Shadow blob at canvas bottom is not the footing and is not a mesh root.
- Real shelter ~2.2–2.5 m; would tower a 1.8 m player if 1:1 with this crop — player frame missing.
- Difference: strongest of the set; still fails 0.125 contact; isometric 3/4 vs ortho siblings.

env_prop_hydrant_meters@4x.png (256x256, 51265 B, sha256 b054d79a…)
- Dual parking meters (left) + white/blue hydrant with chains (right), painted 3/4.
- Occupancy 42.7%. Contact 3.3%. Two objects on one sheet; hydrant mass pulls centroid x to 0.52.
- Hydrant real ~0.7–0.9 m; meters taller. Compound prop: player height vs which object is unknown without packet.
- Difference: two props, one sprite; contact low.

env_prop_newsbox@4x.png (192x256, 38630 B, sha256 22b006a4…)
- Painted teal newsbox on a post, papers in the window. Occupancy 42.0%. Contact 3.3%. x 0.50.
- Typical ~1.1–1.3 m. Plausible vs player if 1:1; unverified.
- Difference: illustration style vs CAD siblings; contact low.

env_prop_parklet@4x.png (768x384, 176867 B, sha256 082c50eb…)
- Isometric wood parklet: bench, deck, succulents, steel corners. Occupancy 31.8%. Contact 2.2%.
- Deck footprint is wide vs player; seat wall ~0.4–0.5 m real, planters ~0.8–1.0 m. Player overlay missing.
- Difference: camera and material OK with shelter/tree; contact low; drop-shadow is not a root.

env_prop_rail_strip@2x.png (1024x256, 1429 B, sha256 aa78c7b4…)
- Flat repeating rail tile, two light rails, gray ties. Occupancy 47.3% but 1429 B = solid fills.
- Contact 26.4% from bottom (pad_t 68, pad_b 67) — vertically centered, not grounded at 0.125. Full-bleed x.
- @2x among @4x candidates. Floor strip, not a standing prop. Player-scale N/A as a height object.
- Difference: wrong density, wrong camera (front-ortho tile), floats vs (0.5, 0.125).

env_prop_seismic_brace@4x.png (256x512, 60859 B, sha256 1fa1f492…)
- CAD-gray X-brace, two posts, tan center plate. Occupancy 32.8%. Contact 4.4% (pad_b 22px).
- Reads building-scale (story height) vs a 1.8 m player if 1:1 on this tall sheet — player frame missing.
- Difference: same untextured family as bike rack / trolley pole.

env_prop_signal_mast@4x.png (192x576, 45736 B, sha256 287010d3…)
- Painted SF-style mast, arm, 3-light head, pedestrian box. Occupancy 22.3%.
- Contact 9.1% (pad_b 52px) — closest of the standing props to 0.125. Bbox x 0.50; mass centroid x 0.60 because of the left arm (do not treat as a Meshy root).
- Real mast ~4–6 m; canvas is tall; player overlay missing.
- Difference: extra bottom pad vs 8px family; arm breaks visual center.

env_prop_street_tree@4x.png (384x512, 149770 B, sha256 ebf9eaf5…)
- Pale sculpted canopy, thin trunk, square tree grate. Occupancy 43.0%. Contact 1.7% (pad_b 8px).
- Street tree real 4–8 m; this crop is a short ornamental. Player overlay missing.
- Difference: grate is top-down-ish under an isometric crown; contact too low.

env_prop_trolley_pole@4x.png (128x640, 21211 B, sha256 e69be8ab…)
- CAD-gray pole, tan base cone, tan cap, short crossarm. Occupancy 16.6%. Contact 8.8% (pad_b 56px).
- Real trolley pole is many meters; this reads as a stick, not overhead plant. Player overlay missing.
- Difference: untextured; near-front ortho; extra bottom pad vs 8px family.

env_prop_utility_covers@4x.png (256x256, 3380 B, sha256 df6df460…)
- Top-down round cover, 12 studs, center ring. Occupancy 62.8%. Contact 5.3% — the whole disc is the ground plane.
- Floor stamp, not a standing prop. (0.5, 0.125) foot pivot is the wrong contract class.
- Difference: orthographic plan vs 3/4 isometric set; 3380 B flat fill.

env_prop_vent_grate@4x.png (384x256, 1070 B, sha256 51e1eb60…)
- Top-down rectangular grate, vertical bars, midline. Occupancy 85.0%. Contact 5.3%. 1070 B.
- Floor stamp. Same contract-class miss as utility covers.
- Difference: plan view; placeholder complexity.

## Differences list (filename)

1. env_prop_barricade@4x.png — 2D cartoon vs painted isometric; 1141 B; contact 7.0% not 12.5%.
2. env_prop_bike_rack@4x.png — CAD-gray; contact 4.4%; do not recommend 41% scale; player scale unverified.
3. env_prop_bus_shelter@4x.png — contact 2.2%; drop-shadow is not a root; no player overlay.
4. env_prop_hydrant_meters@4x.png — two objects one sheet; contact 3.3%; compound scale unknown.
5. env_prop_newsbox@4x.png — contact 3.3%; style outlier vs CAD.
6. env_prop_parklet@4x.png — contact 2.2%; no player overlay.
7. env_prop_rail_strip@2x.png — @2x; vertically centered (26.4%); tile not prop.
8. env_prop_seismic_brace@4x.png — CAD-gray; contact 4.4%; height class unverified.
9. env_prop_signal_mast@4x.png — contact 9.1% (best of standing set); mass not at x=0.5 because of arm.
10. env_prop_street_tree@4x.png — contact 1.7%; mixed grate/crown camera.
11. env_prop_trolley_pole@4x.png — CAD-gray stick; contact 8.8%; not overhead plant.
12. env_prop_utility_covers@4x.png — top-down floor stamp; wrong pivot class.
13. env_prop_vent_grate@4x.png — top-down floor stamp; 1070 B placeholder.

None of the 13 canvases are empty. Tiny byte sizes on barricade / rail_strip / vent_grate / utility_covers are flat fills, not blank alpha.

## Still missing (BLOCK cells)

- Native D-134 comparison packet: nine 2112x978 staged player+prop frames, manifest efc1eedc… — not on this host, not in the git tree. Shipping sprites are not that packet. Player-scale, ground-contact-in-scene, and caption-readability stay BLOCK.
- Caption before/after (Buzz 7d838f06) — not on this host, not in the tree.

## What this lane did not do

No push, no GitHub comment, no merge, no hash replace, no prop shrink, no new art.

Lane 3 stop.
