# Physical Release graphics regression, December 2, 2026

## Report and evidence boundary

At17:35:50UTC the owner reported no graphic assets and no countermeasure choices in signed Release `4d1c45ef128504676efceae8c5330c42b36bf434` on iPhone17Pro (`iPhone18,1`), iOS26.3.1. Issue304 tracks the report. Successful build/install/launch and901 core tests did not establish usability. The original preparation receipt remains historical, not rendering acceptance.

## Reproduction

Against the exact original installed product retained outside git:

```sh
python3 -B scripts/validate_shipping_assets.py \
  ../delivery/device-20261202/DerivedData/Build/Products/Release-iphoneos/SSRuntime.app
```

**OBSERVED:** exit1,1192 missing admitted PNGs. `xcrun assetutil --info` finds11 entries in its Assets.car, comprising launch/icon/color data and no gameplay textures. There are no standalone compiled gameplay atlases. The original app occupies26,201,324bytes.

`project.yml` deleted every resource-bundle RuntimeAssets PNG only in ordinary shipping Release (`ENABLE_TESTABILITY != YES`). Native test builds skipped the deletion and still loaded the raw PNG fallback. This difference explains how test builds could render while the installed product could not. `TextureResolver` needs an atlas or delivered PNG; neither existed in the failed product. `SpriteLibrary.untrimmedSourceImage` also needs source PNGs for outlines, so unproven atlas deduplication was unsafe independently of the absent compiled textures.

## Bounded repair

Commit `1757fcfe9c852da311ba918fcdd611a4e50a457c` removes the deletion and runs a fail-closed actual-product graphics validator after app resource packaging. It checks the bundled catalog, permitted admission status, presence of each delivered PNG, admitted SHA-256 and source dimensions. It never falls back to checkout files. Missing or invalid graphics fail the build rather than produce a blank install. No authoritative code, gameplay, contract, asset or approved image bytes change.

Nine regressions exercise missing shipping files even when matching checkout bytes exist, corruption, wrong dimensions, invalid PNG payloads, empty/ambiguous catalogs, non-admitted records and project wiring. All9 pass normally and with Python optimization. Existing architecture6/6 and runtime-audit7/7 remain passing. The existing CI workflow also runs the mutation tests; no new workflow is introduced.

## Replacement delivery

**OBSERVED,17:43UTC:** clean ordinary signed Release build succeeded, with no renderer test flag or `ENABLE_TESTABILITY` override. Actual product validation passes1192/1192 PNG hashes/dimensions. A separate Pillow decode fully loads1192/1192 images with0 fully-transparent images. Deep/strict signature validation succeeds. Replacement app size68,910,915bytes. Executable SHA-256 at this delivery is `8f30f47b2390cd6dee9c4aacd2aeeb5c237574f644cc0fcb773dbe687ae20427`.

Failed-session Documents were copied before the in-place installation. The repaired product installed and launched with `-SSQA`, PID1482. No app deletion or settings/evidence reset. This is proven repaired graphics delivery, **not owner confirmation of live appearance**. The source at this interim build is the asset repair plus the countermeasure investigation's `UpgradeOverlayHost` access-level-only test seam. Source identity is recorded by hash in [the sanitized repair receipt](graphics-repair-2026-12-02.json). An ordinary signed Release incremental recheck at18:05UTC again reports `BUILD SUCCEEDED`, validates1192 PNGs and passes strict signature verification. Its executable SHA-256 is byte-identical to the installed replacement, so no redundant reinstall was performed. The full core rerun passes901 tests/133 suites in672.263s, exit0.

Evidence is local, outside git: `../delivery/device-repair-20261202/` contains original-bundle-validation.log, build.log, graphics-decoding.json, install.json, launch.json, process.json, pre-repair-copy.json and preserved Documents. The original failed app remains under `../delivery/device-20261202/DerivedData/`. Do not commit personal device identifiers, signing data, containers, raw process lists or binary bundles.

## Separate countermeasure report and acceptance gates

The countermeasure/upgrade choice report is investigated separately through the hosted SwiftUI overlay and actual scene-to-choice boundary. Restoring art does not by itself prove it fixed. Native/model evidence, any narrowed reproduction and rendered evidence must be recorded separately from owner physical confirmation.

Main CI's recurring prop-motion180s timeout remains under open issue292, independent of this packaging repair. Baseline-iPhone12 D-020/D-021, human T903/T904 and physical/release qualification are not established by this change. No issue closure, merge, new art admission or audio-candidate adoption is authorized.
