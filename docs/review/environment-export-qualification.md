# D-134 measured export qualification

Authority: SS-specs PR122 at `ec9b35e3b8c9f8a7e61ae42a9c8351850a345589`. Runtime #295, T1064. **The candidate remains NOT_QUALIFIED.** No asset, original export script, geometry or canonical hash assertion changed.

## What the tool proves

`scripts/qualify_environment_export.py` measures the installed renderer executable and complete artifact tree, OS/architecture, Python executable/version, exact installed NumPy/Pillow file hashes, all three procedural export sources and the approved catalog. Missing, altered or extra pin fields fail before export. It runs the existing fixed registration probe twice in fresh directories, using the measured Python for the postpass, then remeasures all inputs. Both process exits and both output hash maps must match the pre-existing approved catalog. Stale output directories are refused. Logs and mismatch reports survive failure. Capturing a pin does not qualify it.

The scope is deliberately the two registered procedural props. It does not establish original source-machine provenance, Meshy roots, cross-platform equivalence, visual acceptance or new art admission. Existing #291 failures remain red. The unregistered bike rack is not silently included as registered.

## Commands

Use an isolated Python environment with `scripts/export-qualification-requirements.txt`. Run Python with `-s` to exclude unpinned user packages. `BLENDER_ROOT` is the immutable unpacked Blender.app or Linux artifact directory, and `BLENDER` is its executable.

```sh
python -s scripts/qualify_environment_export.py capture-pin \
  --renderer "$BLENDER" --renderer-root "$BLENDER_ROOT" --pin candidate-pin.json
python -s scripts/qualify_environment_export.py qualify \
  --renderer "$BLENDER" --renderer-root "$BLENDER_ROOT" --pin candidate-pin.json \
  --evidence /absolute/path/to/new-evidence-directory
python -s scripts/test_qualify_environment_export.py
python -s -O scripts/test_qualify_environment_export.py
```

The initial eight process/mutation tests passed normally and optimized. A newly created venv installed the pinned dependencies and passed the same eight tests. A ninth regression now verifies relative evidence paths from outside the repository: the tool resolves paths before invoking its subprocess in the repository working directory. All nine passed in the clean venv normally (23.197 seconds) and optimized (19.007 seconds). Tests use an explicitly synthetic executable, not Blender acceptance. Parent discarded the worker's earlier mock-success implementation and tests before integration.

## Actual candidate, November 30, 2026

A retained read-only Blender 4.2.5 LTS arm64 artifact (`27be13ad2d5a`) was measured with Python 3.14.7, NumPy 2.5.5 and Pillow 13.0.0 on Darwin 25.3.0 arm64. Executable SHA256: `a853895a6d44dffa8dc33ba17e4435681c81a0daf8ccd526d634d0bd86bf9574`. Full renderer tree SHA256: `e556fab01a392f22224adb0abcfefbffade2b61cdbad46b0968a6fe767c3fb9e`.

Both actual export processes exited zero. Inputs were unchanged after export. The two runs matched each other exactly but differed from approved outputs:

| Asset | Approved SHA256 | Both candidate runs SHA256 |
|---|---|---|
| Trolley pole | `e69be8ab20f639a79d0a92e98a4a71f0f068ad1119935330c3a0524a132da59e` | `abe181ea190d2c877b2e42c952ffc7304d03e1b99cf02527b24e1b89fb293fb5` |
| Seismic brace | `1fa1f492a5116a223675c22dbcd4d5fbf2b02a47d5e13355959b5f3a8be43483` | `0608f5910327f243cf8cfa9b13f46166aad6fdbd97994dc2bf56c37ed9575540` |

Qualification correctly exited 1. No repeat of this unchanged candidate is warranted to try to force green. Repair requires new source-environment evidence or a separately reviewed deterministic export correction while preserving approved bytes.

Local preserved packet: `~/ss-convergence/delivery/d134-approved-decisions/export-qualification/`. Complete candidate pin SHA256: `0cd804d1868fde7f0318466dbb1f3a7ff751ef7cf9d668a78817630898a6450d`. Complete qualification report SHA256: `5aa47f1305a8bd7350297d4fbb348185e89cad6faaddea2ca7948aa15485053e`. The packet contains both real PNG sets and logs. It is not an accepted environment lock.
