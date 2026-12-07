# Specification Baseline

Status: PINNED

D-135 / D-136 / D-137 candidate adoption: SS-specs D-135 / D-136 / D-137 at `b3b623b879a6c733cc1c1b0b3dd618439e8ef3ee` records owner verbatim sign-off (`2026-12-01 15:36–15:37 UTC`) for OD-1..OD-6, Pass 2.5 whole-game integrated visual cohesion (`docs/review/pass25-integrated-visual-review-2026-12-01.md`), and v1 stack reconciliations: shipping BP-009 foreground prop and permanent building screen-space occlusion (`0.35` alpha over Player and all living enemies, restoring to `1.0`), compact bottom-center control-corridor-clamped boss integrity bar, 36-asset weathered San Francisco environment cohesion pass (independent visual QA **96/100 PASS**), 1,124-frame Pass 2.5 actor polish (independent visual QA **92/100** Character, **90/100** Animation, `0/1,124` clipped frames), integrated HUD vector icons/lighting shadows/camera FX and `playerHit` dark arc backing stroke (independent 8-category native Release QA **90–92/100 PASS**, zero blocking defects), and Linux x86_64 Blender 4.2.5 LTS (`27be13ad2d5a`) two-process byte-identical export qualification (`PINNED_CANDIDATE_REPRODUCES_APPROVED_OUTPUTS`). Ruleset, content, arena, replay identities, `procedural-vfx-003` recipes, and golden gameplay digests are unchanged (`ss-rules-015`). Physical iPhone 12 (`D-020`/`D-021`) and human playtest gates remain open.

| Identity | Value |
|---|---|
| Specification repository | `Zero-State-LLC/SS-specs` |
| Specification commit | `9fb5a91ae204a4125d0db6c05cc9a12f349a7518` |
| Ruleset | `ss-rules-015` |
| Content | `civic-seam-content-010` |
| Arena | `civic-seam-arena-005` |
| Replay schema | `runtime-kernel-001` |
| Diagnostic receipt | `run-receipt-002` |
| Visual language | `visual-language-002` |
| Clip metadata | `clip-metadata-002` |
| Presentation assets | `presentation-assets-004` |
| Arena presentation | `arena-presentation-001` |
| Run shell | `run-shell-001` |

Changing any pinned identity requires:

1. an adopted SS-specs commit;
2. affected contract and task IDs;
3. fixture review;
4. an explicit version migration or fail-closed incompatibility;
5. this file and `ContractVersions.swift` updated together.

Legacy evidence is frozen at `scrimshawlife-ctrl/Surveillance-Survivor@3b20d88d6a6e1fe8f07f45f581359d371fa65d98`. Copying legacy files is prohibited. Bounded reimplementation must follow `legacy-admission.md`.

D-102 adoption: [SS-specs PR #61](https://github.com/Zero-State-LLC/SS-specs/pull/61). Merge the specification before this runtime change. Ruleset-006 replays fail closed; fixture review is in `docs/review/D102.md`.

D-103 candidate adoption: combat-causality.md, T1030–T1034, CC-001–CC-007. Ruleset-007 replays fail closed. Fixture review: docs/review/D103.md. The paired spec branch must merge before the runtime PR; no release merge is claimed.

T1035 / CC-008 phase-3 adoption: weapon/upgrade presentation and protected SwiftUI choice overlay. Presentation evidence stays outside authoritative state; no ruleset, content, arena, event or fixture identity change. Art/device acceptance remains open.

D-104 / BP-001–BP-006 candidate adoption: shared benchmark production contract, T1042–T1046. The exact spec pin now includes source/frame delivery, named 16-frame locomotion scope, persistent Camera states, geometry evidence and staged asset migration. This pin adoption does not declare existing art compliant. Ruleset/content/arena/clip/fixture identities remain unchanged until accepted production assets require a presentation migration. Open runtime gaps and evidence are recorded in `docs/review/D104.md`; spec PR #62 must land before the dependent runtime PR.

BP-007 candidate adoption adds resolution/framing comparisons and explicit ground registration evidence. Gameplay identities and contract/fixture payloads remain unchanged. The reviewed composition remains a test fixture, not admitted production art.

BP-003 timing foundation adoption: exact duration design in animation-timing-migration.md. Existing v1 clips adapt into a shared duration model; no v2 production metadata or new art is admitted. Evidence and remaining migration work: docs/review/animation-timing-foundation.md.

BP-008 adoption: gait/displacement evidence and exact post-collision position sampling for sub-unit locomotion. No controller or digest changes. See docs/review/subunit-locomotion.md.

BP-004 damage marker adoption: persistent world-space damage-stage notches, distinct from HUD remaining integrity. Static Reduced Motion behavior and destruction/removal reconciliation verified. See docs/review/camera-damage-markers/review.md. Camera animation and art acceptance remain open.

BP-005/BP-007 ground-plan clarification adoption: distinguish wall contacts from baked walkable apron; unknown hidden corners cannot be inferred from roof or alpha bounds. No arena, collision or production art change. Study evidence: docs/review/building-wall-study/review.md.

BP-009 adoption: occlusion must preserve Player ground position and solid-boundary readability without false elevation. Lifecycle and continuous/encounter acceptance remain open; current treatments are comparison fixtures only. See docs/review/ground-cue/review.md.

BP-003 target-schema adoption: clip-metadata-002.schema.json and mechanical conversion checks define the next decoder target. Active metadata, animation version, frame IDs and gameplay identities remain v1/current. No v2 delivery or new art is admitted.

BP-003 event-facing adoption: one-shot occurrences carry event-facing/start tick, select exact lifetime and tick-sampled frames, preserve live-state fallback and expire without extension. Core and simulator evidence: docs/review/reaction-occurrence/review.md. Visual turning acceptance and active v2 delivery migration remain open.

BP-002 controlled-source pilot adoption: editable character rig and measured contact/limb continuity experiment, followed by benchmark costume/facing and renderer gates. A rig scaffold is not admitted art; production resources and gameplay identities stay unchanged.

BP-007 high-resolution outline clarification adoption: explicit source-pixel/logical-mask separation, constant equal-framing faction treatment, post-action frame correctness and bounded allocation/cache evidence. Runtime #124 remains open; pin adoption alone does not fix or accept 384px production assets.

BP-010 comparison adoption: compare existing, reduced-opacity and absent Player border in the benchmark fixture before selecting painted-art contrast. Normal play retains D-094; gameplay identities and contract payloads apart from the specification pin remain unchanged.

BP-002 layered-source clarification adoption: setup-pose part ownership, preserved costume proportions, authored hidden overlaps and joint-range review precede the south cycle. Pin adoption does not admit the partial layered study. See docs/review/layered-source/review.md. Gameplay identities, active clips, fixtures and production textures remain unchanged.

BP-002/BP-008 elevated-motion clarification adoption: source/anatomical measurements are distinct from projected lengths; layered motion requires reviewed depth treatment and authored foot contacts. The eight-joint source scaffold is not a gait. Gameplay identities, fixtures and active artwork remain unchanged. See docs/review/projected-motion/review.md.

BP-008 displayed-playback clarification adoption: source, exported-frame and actual displayed contact are distinct evidence. Moving benchmark observations must retain playback and record post-action frame identity with authoritative and rendered positions. Static composition remains a separate fixture; no phase policy or art admission follows from this pin change.

BP-001/BP-010 field contrast adoption: compare existing fill, dark contour and paired contour on the unchanged solid-clipped field path. D-104/T1045–T1046; presentation comparison only, no ruleset/content/arena/replay or active art migration. Recorded selection and coordinated visual-contract update remain required before changing shipping treatment.

BP-001 street-surface comparison adoption: separate repeating surfaces from placed continuous curb/embedded rails in the benchmark fixture. T1042/T1046; authored presentation parameters only, no arena, ruleset, content or active art migration. Legal arena integration and visual acceptance remain open.

D-105/D-106 adoption: SS-specs #67 (device checks no longer wait for the D-104 art review) and #68 (`run-shell.md` § 13 interruptions, T1050, RS-025–RS-032). No contract or fixture changed between `d6027758` and `a2119c93` (`git diff --stat` on `contracts/` and `fixtures/` is empty), so this is a pin move only. Ruleset, content, arena, replay and presentation identities are unchanged. T1050 is implemented in this runtime change; the iOS interruption sequence itself still needs a physical-device session.

D-107/D-108 adoption: SS-specs #73 (`run-shell.md` § 14 Court rehearsal, T1051, RS-033–RS-040), #74 (BP-011 palette report, BP-012 breadth-first bar) and #75 (status). No contract or fixture changed between `a2119c93` and `0f0fb95f`, so this is a pin move only. T1051 is implemented in this runtime change. Ruleset, content, arena, replay and presentation identities are unchanged.

D-109 adoption (SS-specs #76, ruleset `ss-rules-009`): Court release and Court Lockdown (T1052, EX-021–EX-024, BO-010–BO-012). `versions.json`, `runtime-kernel-001` and the four golden fixtures change. The new digests were computed independently from the reviewed ruleset-008 canonical states with only `rulesetVersion` replaced (SS-specs `docs/review/D109.md`), and actual execution reproduces them. `ss-rules-008` replays fail closed. Content, arena and presentation identities are unchanged.

D-110 adoption (SS-specs #77): Tamper floor marker on the Exposure meter (UI-012–UI-014). No contract or fixture change; pin move only. Presentation only.

D-111 adoption (SS-specs #78): Captain and Daemon caption copy (AH-007, AH-008). No contract or fixture change; pin move only. Presentation only.

D-112 adoption (SS-specs #79): Share as an incident report (RS-041, RS-042). No contract or fixture change; pin move only. Presentation only.

D-113 adoption (SS-specs #80, ruleset `ss-rules-010`, content `civic-seam-content-007`): upgrade parity (T1053, UP-011–UP-014). Ricochet continues from an enemy hit only when the hit defeats it; Signal Jammer lowers each M-A/M-B heat reinforcement by 1, minimum 0, and the heat caption reads the same reduced count. `combat-content-007` (`upgrades-002`) carries both values, validated against the simulation constants. `versions.json`, `runtime-kernel-001` and the four golden fixtures change; the new digests were computed independently from the reviewed ruleset-009 canonical states with only the ruleset and content identities replaced (SS-specs `docs/review/D113.md`), and actual execution reproduces them. `ss-rules-009` replays fail closed. Arena and presentation identities are unchanged.

D-114 adoption (SS-specs #82, ruleset `ss-rules-011`): corner pursuit (T1054, EN-036–EN-041). An aware standard enemy whose line to the Player is blocked steers for the specified corner of the blocking solid (`CornerPursuit`); the Correlator charge and the Witch cast begin only with a clear line. `versions.json`, `runtime-kernel-001` and the four golden fixtures change; the new digests were computed independently from the reviewed ruleset-010 canonical states with only `rulesetVersion` replaced (SS-specs `docs/review/D114.md`), and actual execution reproduces them. `ss-rules-010` replays fail closed. Content, arena and presentation identities are unchanged.

D-115 adoption (SS-specs #83, ruleset `ss-rules-012`, content `civic-seam-content-008`): Signal Jammer cancels heat reinforcements (T1055, UP-013). `heatReinforcementReduction` is 2 in `combat-content-008` (`upgrades-003`) and in `ExposureState`, validated against each other; no M-A/M-B wave gains heat reinforcements under the Jammer and no caption shows. `versions.json`, `runtime-kernel-001` and the four golden fixtures change; the new digests were computed independently from the reviewed ruleset-011 canonical states with only the ruleset and content identities replaced (SS-specs `docs/review/D115.md`), and actual execution reproduces them. `ss-rules-011` replays fail closed. Arena and presentation identities are unchanged. The pinned commit also carries the accepted intent `2026-10-30-captain-goes-round-solids` (#84).

D-116 adoption (SS-specs #85, ruleset `ss-rules-013`): the Captain goes round solids (T1056, BO-025, BO-026). `BossSystem` steers for the `CornerPursuit` approach point with the Captain's radius and drops its orbit while routing; no leash. Recorded limit BO-026: a gap narrower than the Captain with a clear line through it still holds it. `versions.json`, `runtime-kernel-001` and the four golden fixtures change; the new digests were computed independently from the reviewed ruleset-012 canonical states with only `rulesetVersion` replaced (SS-specs `docs/review/D116.md`), and actual execution reproduces them. `ss-rules-012` replays fail closed. Content, arena and presentation identities are unchanged.

D-118 adoption (SS-specs #87, ruleset `ss-rules-014`, content `civic-seam-content-009`): the Captain's path search (T1057, BO-025–BO-028). Without a body-clear line to the Player, `CaptainPath` follows the shortest path of body-clear legs around the live solids and drops its orbit while routing. Base speed is 96 (`combat-content-009`, `bosses-002`). This replaces the Captain corner rule from D-116, including the body-clearance amendment that shipped inside SS-runtime #163. `versions.json`, `runtime-kernel-001` and the four golden fixtures change; the new digests were computed independently from the reviewed ruleset-013 canonical states with the ruleset and content identities replaced (SS-specs `docs/review/D118.md`). `ss-rules-013` replays fail closed. Arena and presentation identities are unchanged. The asset catalog's `specificationCommit` moves with this pin; its entries do not.

D-119 adoption (SS-specs #89): lethal warning, option 2 (T1058). A telegraph or a 60-tick contact horizon that would remove the current Integrity shows `LETHAL THREAT` ahead of Lockdown and Extraction. The card is presentation only: no lethal-warning event, no golden-stream change, and no ruleset, content, arena, or replay identity change. No admitted file matches the cue, so the carriers are the card and the `warning` haptic. The asset catalog's `specificationCommit` moves with this pin; its entries do not.

D-120 adoption (SS-specs #90): own the existing shell labels `START`, `SETTINGS`, and `RESTART` (T1059). No rename and no new control. Run-shell § 8.1 stays open. No contract or fixture change; pin move only. Ruleset, content, arena, and replay identities are unchanged.

D-121 adoption (SS-specs #91): the Victorian Vendor mine is a clear-filled ring (T1060). One light neutral stroke, white 0.92 at alpha 0.95, weight 2 while arming and 4 once armed. Arm, life, radius, damage, and the cap of two are unchanged. No caption and no asset id. No ruleset or content identity change. The asset catalog's `specificationCommit` moves with this pin; its entries do not.

D-123 / T1061 candidate adoption (SS-specs #115, owner intent accepted 2026-11-15 23:18 UTC): new diagnostic writes declare `run-receipt-002`, preserve Camera/objective evidence and record the selected upgrade as exact ID plus `upgrades-003`. Historical v1 schema and archived bytes remain unchanged. Archive reads report identity recognition without conformance certification; unsupported writer identities fail before side effects. RC-001–RC-008 govern verification. Ruleset, content, arena, replay schema and golden gameplay digests are unchanged. The asset catalog pin field alone follows the specification commit. **Merge SS-specs #115 before this dependent runtime change.** Candidate implementation is not main adoption, defect closure or physical acceptance.

D-122 / D-124 / D-125 / D-126 Stage-1 candidate adoption (`SS-specs #116` at `0e0290eda4eb66792cf215f4ba52f0f95ebbd357`): `visual-language-002`, `clip-metadata-002`, `presentation-assets-004`, `arena-presentation-001`, and canonical `run-shell-001` (`PAUSED` overlay, RS-043–RS-046).

D-127 Stage-2 candidate adoption (`SS-specs #117` at `91631e59e9afa1d053c5a62775ca4adb35286a22`, reconciled at `fdbfa65a90cb02c7ffe0945898589c851b93856a` for `PD-001`/`PD-002`, `T1061`, Gate `C-003` p95, `D-128` Stage A emulated qualification gate, and `ss-rules-015` `T305` pacing report): ruleset `ss-rules-015`, content `civic-seam-content-010` (`combat-content-010`), and arena `civic-seam-arena-005`. Blackout-gated Extraction pursuit (`xp-01..04`, up to 4 aware `autonomousInformant` pursuers when `< 8/8` Cameras destroyed, silent at `8/8` Network Blackout), `improperSearchDaemon` `CaptainPath` corner Dijkstra routing, Authority Court rear barrier lock-in (`gate-mc-forward` + `gate-elite-forward`), armed/1-tick-from-arming Vendor mine `LETHAL THREAT` warning, and calibrated `SURGICAL` (`damageTaken <= 75`) and `SWIFT` (`elapsedTicks < 17100`) medals. `ss-rules-014` replays fail closed; all four golden fixtures and complete-run vectors are refreshed for `ss-rules-015`.

D-129 Player family adoption (`SS-specs #118` at `bb391385a01c62e9800b7ceaee75c78291f3149e`, owner family sign-off 2026-11-29): replaces all 204 Player frames (`9` clips × `4` non-mirrored elevated facings `n/e/s/w`) in `RuntimeAssets/` and `App/Assets.xcassets/player.spriteatlas/` with the deterministic Blender 4.2.5 LTS + scripted painterly-inked post-pass master (`art/player/player_master.blend`) and updates `asset-catalog-001.json` hashes. Zero gameplay/ruleset/digest change (`ss-rules-015` unchanged). Physical iPhone `D-020`/`D-021` 60 FPS live-motion acceptance remains open.

D-130 Municipal Camera family adoption (`SS-specs #118` at `83e9be6d7d2bdfc58740b115677b27034f77453d`, owner sign-off 2026-11-29): replaces all 16 Municipal Camera frames (`6` clips × `4` persistent `BP-004` damage tiers) in `RuntimeAssets/` and `App/Assets.xcassets/surveillance_ui.spriteatlas/` with the sculpted Meshy 7 + Blender 4.2.5 LTS SF cast-iron surveillance mast master (`art/camera/camera_master.blend`) and updates `asset-catalog-001.json` hashes. Zero gameplay/ruleset/digest change (`ss-rules-015` unchanged). Physical iPhone `D-020`/`D-021` acceptance remains open.

D-133 / BP-007 registration correction (`SS-specs #118` at `5d559319fc54ff5d42b468c2f1ab40cf5a23e38c`): two procedural prop hashes change after scale-preserving source-camera registration to existing ground anchors. Geometry, placement, gameplay identities and all other catalog entries are unchanged. This is not fresh visual-owner acceptance. The bike rack and unreviewed Meshy roots remain unresolved under #280. See `docs/review/d133-prop-registration.md`.

D-131 Standard Enemy squad adoption (`SS-specs #118` at `edeb2226c8ab9840eb4dcfaf3cd29980a0125e56`, owner sign-off 2026-11-29): replaces all 520 standard enemy frames (`autonomousInformant`, `cableCarCorrelator`, `fogAnalyticsCloud`, `sutroSignalWitch`, `victorianVendor`) in `RuntimeAssets/` and `App/Assets.xcassets/enemies_standard.spriteatlas/` with sculpted Meshy 7 + Blender 4.2.5 LTS masters (`art/enemies/*/`) and updates `asset-catalog-001.json` hashes. Zero gameplay/ruleset/digest change (`ss-rules-015` unchanged). Physical iPhone `D-020`/`D-021` acceptance remains open.

Re-pin (2026-12-01): candidate pin `b3b623b879a6c733cc1c1b0b3dd618439e8ef3ee` (open SS-specs #122 head) moves to SS-specs `main` at `c5243d9b2ccd4709efbdf0d5ac48a61f1e8e1ad2` (#125, which landed #118 and #122). `contracts/` and `fixtures/` are byte-identical at both commits, so only the pin moves.
