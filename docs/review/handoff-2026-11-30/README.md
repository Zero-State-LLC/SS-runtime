# Mac handoff: visual benchmark convergence

Prepared November 30, 2026 UTC for continuation on the Mac. Start here, then read the repository's `AGENTS.md` and `SPEC_BASELINE.md`.

## Branches and PRs

- Runtime: `Zero-State-LLC/SS-runtime`, branch `feat/environment-fidelity-pipeline`, existing PR **#277**, based on `feat/elite-boss-pipeline`. This handoff is added to that PR, not a duplicate or a merge.
- Specification: `Zero-State-LLC/SS-specs`, branch `intent/player-source-pipeline-20261129`, existing PR **#118**, head/pin `5d559319fc54ff5d42b468c2f1ab40cf5a23e38c`. No specification changes were needed for this handoff.
- Last fully native-validated runtime implementation: `41865474ea62b5cbc3a56dc46f5f8eb3cf128538`, CI run **46269113573**, all five jobs passed. Later handoff commits only package documentation/evidence. Check their CI separately; the old run does not certify a newer SHA.

From fresh sibling working directories, with GitHub CLI authenticated:

```bash
gh repo clone Zero-State-LLC/SS-runtime
cd SS-runtime
gh pr checkout 277
git status --short
gh pr checks 277
cd ..
gh repo clone Zero-State-LLC/SS-specs
cd SS-specs
gh pr checkout 118
git rev-parse HEAD
```

For an existing checkout, preserve any local edits first, then fetch and use `gh pr checkout`. Do not reset or discard local Mac work.

## What is done

- Legal scene capture now reaches an ordinary-command competent-pilot seed1 tick1500, rather than silently exporting an unmet setup predicate. Expected digest is `0da84d57869cf45436ba06cff8656d30c790e94ac67c8daf1e946c7935136bfe`.
- Two procedural prop roots were corrected at unchanged scale in earlier commits. Rack scale and the semantic Meshy parklet root remain undecided.
- Static and live prop-opacity comparisons are test-only. Shipping opacity policy, gameplay, core, collisions, contracts and camera framing were not changed by the motion experiment.
- Four live Debug runs use the real touch controller and post-action observer: full/half input, normal/Reduced Motion. Native continuation replay matches actual inputs. Parklet entry/clear/re-entry/clear and exact opacity/pixel restoration validate.
- Actual downloaded evidence: 878 display PNGs and 48 capture sets, each with native/half/grayscale opaque/candidate/restored images. Prior Debug and Release shipping/static-comparison PNGs byte-match baseline `b423a8f`.
- Debug XCTest40 + Swift Testing144 and Release XCTest3 + Swift Testing138 passed at4186547. Python validator has36 passing adversarial tests. The Debug-only live experiment is not claimed to execute in Release.

## Durable evidence included in Git

- `motion/REVIEW.md`: full verified results and limitations.
- `motion/*-transitions.png`: all four inspected transition contact sheets.
- `motion/observed-summary.json`, `motion/manifest.json`, `motion/*-commands.json`: measured records, exact manifest and four full seed1 command replays.
- `motion/ci-provenance.json`: exact historical run/head/job status.
- `motion/review_motion.py`: regenerate contact sheets from a complete downloaded motion directory.
- `history/`: prior static/capture reports, receipt/coverage defect reports, ordinary-route feasibility reports and static-comparison checker.
- `parklet-probe/`: unadopted source-root hypothesis, measured reports, two diagnostic renders and probe scripts. These are historical experiments, not approved assets. Read their original path/configuration assumptions before adapting scripts to the Mac. Do not blindly execute historical absolute paths.
- `merge-readiness.md`: time-stamped stack and approval analysis. Historical snapshots must be refreshed before any merge.

Copied reports retain original Linux scratch paths for provenance. Use the files here and the artifact download below on the Mac. The committed manifest references full per-frame PNGs that are NOT included in this bounded15MB handoff, so do not run the full artifact validator against this reduced evidence folder.

## Download full native artifacts promptly

The raw Debug artifact is about900MB compressed and Release about52MB. They contain logs, xcresults and full image evidence. As verified during handoff, Debug expires **December 6, 2026 at14:26:25 UTC** and Release at **13:59:10 UTC**. Preserve them locally before expiry. Generated build caches, xcresults and hundreds of megabytes of per-frame PNGs are deliberately not added to Git.

Run from the runtime repository:

```bash
mkdir -p ../ss-evidence-4186547
gh run download 46269113573 -R Zero-State-LLC/SS-runtime \
  --name app-tests-Debug --dir ../ss-evidence-4186547/debug
gh run download 46269113573 -R Zero-State-LLC/SS-runtime \
  --name app-tests-Release --dir ../ss-evidence-4186547/release
python3 -m venv ../ss-evidence-4186547/venv
../ss-evidence-4186547/venv/bin/python -m pip install Pillow
../ss-evidence-4186547/venv/bin/python -B scripts/test_validate_prop_motion.py
../ss-evidence-4186547/venv/bin/python -B scripts/validate_prop_motion.py \
  ../ss-evidence-4186547/debug/ss-whole-scene-plates/prop-motion-debug
../ss-evidence-4186547/venv/bin/python \
  docs/review/handoff-2026-11-30/motion/review_motion.py \
  ../ss-evidence-4186547/debug/ss-whole-scene-plates/prop-motion-debug \
  ../ss-evidence-4186547/review
```

For a new native run use the repository README and `.github/workflows/ci.yml` commands: `swift test`, `xcodegen generate`, and the documented Xcode simulator test invocation. CI uses a Swift6.2+ toolchain for core tests and Xcode16.4 for the app. Select an installed compatible toolchain deliberately. The live test takes about8.6minutes alone and the complete Debug job took about43minutes. Per-frame PNG work slows callbacks dramatically, so these captures are NOT60FPS/performance evidence.

## Next work and boundaries

1. Review the preserved candidate/control evidence and decide production prop eligibility/transition treatment through the specification/owner process. Do not silently turn the0.35 test parameter into shipping behavior.
2. If extending diagnostics, cover simultaneous overlapping occluders, building transitions, corners/scene edges and restart/removal lifecycle. Current route observes parklet and signal mast sequentially, maximum simultaneous selection1.
3. Resolve rack scale and semantic Meshy ground-root decisions. Rendered parklet dec09 arena root is(869,555), distinct from presentation-contract(872,548). No authoritative placement was altered to hide that discrepancy.
4. Perform physical iPhone D-020/D-021 on actual hardware. They remain **BLOCKED**, regardless of CI's `device-sitting` job name.
5. Refresh stacked PR review/draft/spec-main gates before an authorized merge. Do not merge or bypass owner approval just because CI is green.

Open runtime issues: **#278** Linux receipt creationDate tie-precondition defect (full889-test run has one known failure), **#279** scene coverage/acceptance limits, **#280** remaining prop registration decisions, **#281** missing-export defect repaired and verified at4186547, left open pending integration. Native green does not erase the Linux failure. No tests were weakened to hide it.

All implementation changes are on the existing PRs. Local tool caches, rejected Blender checkpoints and duplicate build outputs are not shipping work and were not staged. No PRs were merged, no owner/physical acceptance was granted, and no Meshy credits were spent.
