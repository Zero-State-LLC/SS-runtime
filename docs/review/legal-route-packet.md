# Reproduce the legal-route review packet

This is evidence tooling, not an acceptance gate for art, motion, physical performance or human playability. It does not replay the simulation in Python. The app test performs authoritative replay checks before publishing its packet.

## Obtain exact-run evidence

Use a new directory for each run and configuration. Preserve failed and incomplete historical packets rather than overwriting them.

```bash
RUN=46357276342
CONFIG=Release
EVIDENCE="$JCODE_SCRATCH_DIR/legal-route-$RUN-$CONFIG"
mkdir -p "$EVIDENCE"
gh run view "$RUN" --json databaseId,headSha,status,conclusion,jobs > "$EVIDENCE/run.json"
gh api "repos/Zero-State-LLC/SS-runtime/actions/runs/$RUN/artifacts" > "$EVIDENCE/artifacts.json"
gh run download "$RUN" --name "app-tests-$CONFIG" --dir "$EVIDENCE/download"
xcrun xcresulttool get test-results summary \
  --path "$EVIDENCE/download/SSRuntime.xcresult" > "$EVIDENCE/xcresult-summary.json"
```

Inspect `run.json`, the selected artifact metadata and `xcresult-summary.json`. A completed Release job does not mean a still-running Debug job has passed. A green test badge does not prove the archive contains its advertised images.

## Validate and package

`validate_legal_route.py` is standard-library only. It checks the pinned evidence schema, per-profile seeds, run/replay/terminal digest equality, contiguous commands, per-plate filenames and PNG headers. It reports missing milestone types rather than silently treating a subset as complete.

```bash
python3 scripts/validate_legal_route.py "$EVIDENCE/download/ss-whole-scene-plates"
python3 -m venv "$EVIDENCE/venv"
"$EVIDENCE/venv/bin/python" -m pip install -r scripts/review-requirements.txt
SOURCE="$(gh run view "$RUN" --json headSha --jq .headSha)"
"$EVIDENCE/venv/bin/python" scripts/package_legal_route.py \
  "$EVIDENCE/download/ss-whole-scene-plates" "$EVIDENCE/review" \
  --source "$SOURCE" --run "$RUN" --configuration "$CONFIG" --require-complete
```

The packager copies only manifest-referenced files into private staging, revalidates their SHA-256 identities, verifies and fully decodes each PNG, rejects blank images, and publishes `index.html` plus `validation.json`. Existing output paths are refused. Failed copies/decodes do not publish an incomplete destination. Omit `--require-complete` only when intentionally packaging a historically incomplete packet; its missing census remains visible.

The source/run arguments are **caller-supplied provenance labels**, not independently authenticated by the packaging script. Keep the downloaded GitHub metadata and xcresult beside the packet. A filename hash is an integrity measurement, not proof of which commit generated a file.

## Verified publication boundary checks

November 30, 2026: a clean virtual environment installed the pinned Pillow12.3.0 dependency. All12 packaging tests passed normally and with `python -O`, with no skips. All33 metadata-validator tests also passed in both modes. The final Release packet from capture source7c118b31/run46357276342 was packaged successfully in that clean environment:144 decoded nonblank PNGs,3 replays, all14 milestone types, manifest SHA256 `f75fae90fe4a9035168db11163943465601e6b87994c0f04596684e8a3a96c04`.

Tests explicitly cover a corrupt PNG body that passes header validation, blank images, missing Pillow, incomplete census, existing/dangling output paths, mid-copy failure cleanup, mutation during copy, real CLI failure, HTML escaping, copied file hashes and every gallery link. Parent replaced a worker draft that skipped missing-Pillow coverage and did not actually exercise CLI or injected copy failure. No skipped test is counted as evidence. These checks run in the existing spec-parity CI job.

## Review, do not infer acceptance

Open `review/index.html` and inspect actual images, especially terminal result rows, actor/telegraph visibility, HUD overlap and apparent occlusion. A milestone predicate, a sprite canvas inside the viewport, a decoded nonblank PNG and a readable scene are different checks. Static imagery cannot establish cadence, foot contact, gesture usability, thermal behavior or shipping frame-time distributions.

Tests:

```bash
python3 -B scripts/test_validate_legal_route.py
python3 -B -O scripts/test_validate_legal_route.py
"$EVIDENCE/venv/bin/python" -B scripts/test_package_legal_route.py
"$EVIDENCE/venv/bin/python" -B -O scripts/test_package_legal_route.py
```
