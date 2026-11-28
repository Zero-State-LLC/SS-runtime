# Receipt v2 and next-slice handoff

Updated: 2026-11-16 00:03 UTC. Owner accepted receipt execution on November 15 at 23:18 UTC and the ten-slice plan on November 16 at 00:01 UTC. Neither authorizes merges or chooses BP-001 projection.

Runtime PR #235, branch `fix/receipt-v2-contract`, depends on SS-specs #115 D-123/T1061 at final contract pin `194ded987740a330bce50bd23cd0dcdcadebc853`. Merge specification first, runtime second, only after explicit authorization. QA-only #234 is separate. Defects runtime #233/specs #114 remain open until adopted repair is verified.

Evidence and consumer inventory: `docs/review/receipt-v2-20261115.md`. Local core: 855 tests/125 suites, separate placement 9 and fairness 1, pinned sitting four profiles, native Debug 166 and Release 124 logical tests, zero native failures/skips, all commands exit 0. Final-pin integration validates 11 repeated actual archived outputs and rejects 132 mutations; final-pin targeted archive/receipt/golden tests pass 22/5. Historical schema/observed receipt hashes unchanged. Original implementation commit62cf6f9 has all five remote CI jobs green in run43775461066; final correction publication requires latest-head CI verification.

A complete legal-input SE simulator run succeeded: tick17776, Integrity11, Cameras7/8, same gameplay digest as v1. The committed actual v2 JSON validates against final schema, differs only in envelope identity/upgrade shape, and coexists with exact old bytes in the installed app archive. Not manual, Release-play or physical-device evidence. Host logs/xcresults: `/Users/appliedalchemylabs/.jcode/scratch/ss-receipt-v2-20261115`.

Next approved slice: prepare BP-001 original-reference versus midpoint comparison in the actual704×326 renderer, then request the owner-reserved projection decision. Use the newer D-108 breadth-first sequence after this gate. Preserve accepted0.375s Player timing. Do not resume recorder/OBS troubleshooting. No production art admission, new gameplay, physical acceptance or expansion is implied. Follow with remaining Player releases/facings, municipal Camera, existing enemy roles, environment, shared scene, reviewed-family admission and device/human QA as the approved plan allows.

---

## SS QA handoff (runtime #234, merged to main)

Updated: 2026-11-15 23:03 UTC.

Published evidence: runtime PR #234 on `qa/2026-11-15`. Initial evidence commit: `f8f608b144a7e478bffa4360a57af31c4e9f64ac`. Initial CI run `43772601765` was still running when the PR was opened. Re-fetch the latest PR head and checks before claiming remote CI success. Defect #233 and acceptance board #135 both link to the evidence PR.

## Request and authority

User requested QA on SS. This pass records evidence and defects, not release approval. Previous explicit merge approvals applied to earlier audit PRs, not this new evidence branch. Do not merge this PR, bypass review, change branch protection, weaken assertions or move a product pin without the required approval.

## Result

QA run is complete with a contract defect. See `docs/review/qa-2026-11-15.md` and its sibling evidence directory. Tested runtime `df8473713a3d37aeca05d4e1110f979f197b9ceb`, current specs `983a4ca3427bd8a9d30056bccf356fe0f715312e`, runtime authority pin `b1ed874e1e8eb0e61b2174b9093201e9a61e1a4b`.

- Full deterministic core: 850 tests in 123 suites pass, exit 0. Camera placement 9 and fairness 1 pass separately.
- Separately enabled headless daily sitting: all four pinned profiles pass, exit 0. This is a UTC 2026-11-02 fixture, not a phone playtest.
- Native Debug: 166 logical tests / 169 parameter-expanded executions, zero failures/skips. Native Release: 124 / 127, zero failures/skips. Both `TEST SUCCEEDED`, exit 0.
- Specs validators, Python export/palette/audit regressions and pinned payload parity pass.
- Clean SE simulator: title, Settings, largest accessibility text scrolling, Start, pause, verified Home/foreground requiring Resume, and successful DEBUG legal-input full run observed.
- Real archived receipt FAILS its pinned schema with three errors. Independent reproduction is committed and intentionally exits 1.

## Open defect and next work order

Runtime **#233**: archived run receipt fails pinned schema while receipt suites pass. The root camera summary fields are forbidden by `additionalProperties:false`, objectives omit required `extraction`, and an upgrade string violates object/null type. Existing receipt assertions explicitly expect some of the conflicting output. No tests, fixtures, gameplay, schema, pin or CI was changed to force green.

**Gate:** obtain the authoritative product/contract decision for reconciling schema, serializer and tests. Then implement the accepted shape/migration and real serialized-receipt schema coverage. Do not silently patch schema or tests based on this receipt alone. The QA evidence PR requires owner review and separate merge approval.

## Evidence and remaining acceptance

Selected captures, actual archived receipt, extracted xcresult summaries and headless log are in the evidence directory. Full local raw logs and xcresult bundles: `/Users/appliedalchemylabs/.jcode/scratch/ss-qa-20261115/`.

Physical iPhone is unavailable. D-020/D-021 device measurements, interruptions on hardware, touch feel, VoiceOver usability, three consecutive phone runs, twenty manual restarts, owner art admission and independent playtests remain unverified. Runtime #135 remains open. Three long opt-in sweeps remain explicitly unrun, as listed in the QA report. This work does not close Gates A–G, T903/T904 or the expansion gate.
