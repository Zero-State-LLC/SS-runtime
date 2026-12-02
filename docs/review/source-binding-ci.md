# Continuous historical source-binding verification (#287)

## Authority and defect

Accepted `intent/2026-11-28-architectural-entropy-governance.md` governs fail-closed automated CI guards. At integrated revision `d6205410`, the six new source-binding regressions were only invoked manually. The existing workflow never executed them. Adding only their command would also fail under `actions/checkout`'s shallow history, because the historical success case intentionally requires the original measured PNG at commit `56bf0224fabcf69bc16abf73f19312bf7838e81a`.

## Repair

The existing `spec-parity` job explicitly fetches that single historical commit with `git fetch --no-tags --depth=1 origin <exact SHA>`, then runs `python3 -B scripts/test_building_registration_source_binding.py`. No new workflow, broad history fetch, hidden success fallback, skip, synthetic replacement image, or edited historical evidence. All five original runtime audit guards remain unchanged. One added guard verifies the ordered fetch and invocation and rejects failure suppression in that job.

## Evidence, November 30, 2026

1. Before the workflow repair, the additive wiring guard failed: six tests, one expected failure. Log: `$JCODE_SCRATCH_DIR/ss-convergence-evidence/source-binding-ci-red.log`.
2. After repair, runtime audit guards 6/6, source-binding tests 6/6, architecture guards 6/6, and checkout-isolation tests 2/2 passed.
3. Created a fresh depth-one clone of `29c096ab` in scratch and confirmed the historical commit was absent. Sparse checkout included the real current image, historical measurement JSON, contracts and scripts.
4. All six tests ran before the fetch. Exactly the real historical-source success test failed, rather than skipping. The command harness initially expected unittest to label this as an error, but its actual result was an assertion failure. Corrected only that harness expectation; no production or test assertions changed.
5. Ran the exact workflow fetch against the real GitHub origin. All six regressions then passed in 0.640 seconds, exit 0, and the harness emitted `SHALLOW_ACCEPTANCE_PASSED`.

Before/after logs remain in `$JCODE_SCRATCH_DIR/ss-convergence-evidence/source-binding-ci.VVNxvB/`. This proves the shallow-checkout workflow inputs locally. Hosted CI completion remains separately tracked in the convergence ledger; no remote pass is inferred.

Swift/App source, gameplay contracts, assets, pins and golden digests are unchanged by this follow-up.
