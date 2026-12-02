#!/usr/bin/env python3
"""TDD verification suite for the D-133 Environment Fidelity upgrade (36 upgraded env_* assets)."""
from __future__ import annotations

import hashlib
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
import numpy as np
from PIL import Image

ENV_DIR = Path(__file__).resolve().parent
REPO_ROOT = ENV_DIR.parents[1]
CAND_DIR = ENV_DIR / "candidates"
CATALOG_PATH = REPO_ROOT / "Sources/SurveillanceCore/Resources/contracts/asset-catalog-001.json"

UPGRADED_PREFIXES = ("env_solid_", "env_camera_captain_", "env_prop_", "env_ground_")
NON_CLIPPED_PREFIXES = ("env_solid_", "env_camera_captain_", "env_prop_")
BORDER_EXEMPT = {"env_prop_rail_strip"}  # Full-bleed horizontal rail strip


def sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


class EnvironmentPipelineTests(unittest.TestCase):
    def test_registered_procedural_roots_and_exports_preserve_scale(self) -> None:
        blender = os.environ.get('SS_BLENDER') or shutil.which('blender')
        self.assertIsNotNone(blender, 'Set SS_BLENDER or put Blender 4.2.5 LTS on PATH for source-registration verification')
        self.assertTrue(Path(blender).is_file(), f'Blender executable does not exist: {blender}')
        presentation = json.loads((REPO_ROOT / 'Sources/SurveillanceCore/Resources/contracts/arena-presentation-001.json').read_text())
        anchors = {p['assetId']: p['anchorNormalized'] for p in presentation['propPlacements'] if 'anchorNormalized' in p}
        catalog = {r['assetId']: r for r in self._target_records()}
        baseline_scales = {'env_prop_trolley_pole': 4.833795070648193,
                           'env_prop_seismic_brace': 3.3626139163970947}
        with tempfile.TemporaryDirectory() as directory:
            run = subprocess.run([blender, '--background', '--factory-startup', '--python-exit-code', '1',
                                  '--python', str(ENV_DIR / 'check_prop_registration.py'), '--',
                                  '--check', '--render-to', directory], capture_output=True, text=True, timeout=60)
            self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
            lines = [line.removeprefix('PROP_REGISTRATION=') for line in run.stdout.splitlines()
                     if line.startswith('PROP_REGISTRATION=')]
            self.assertEqual(len(lines), 1)
            measured = {r['assetId']: r for r in json.loads(lines[0])}
            for aid, scale in baseline_scales.items():
                with self.subTest(asset=aid):
                    self.assertAlmostEqual(measured[aid]['rootXY'][0], anchors[aid]['x'], places=5)
                    self.assertAlmostEqual(measured[aid]['rootXY'][1], anchors[aid]['y'], places=5)
                    self.assertEqual(measured[aid]['orthoScale'], scale, 'Registration must not change displayed object scale')
                    self.assertEqual(sha256_file(Path(directory) / catalog[aid]['runtimePath']), catalog[aid]['sha256'])
            meshy_lines = [line.removeprefix('MESHY_PROP_REGISTRATION=') for line in run.stdout.splitlines()
                           if line.startswith('MESHY_PROP_REGISTRATION=')]
            self.assertEqual(len(meshy_lines), 1)
            meshy_measured = {r['assetId']: r for r in json.loads(meshy_lines[0])}
            self.assertEqual(len(meshy_measured), 6)
            expected_meshy_roots = {
                'env_prop_street_tree': (0.50112, 0.20919, False),
                'env_prop_hydrant_meters': (0.23160, 0.09769, False),
                'env_prop_newsbox': (0.50886, 0.14794, True),
                'env_prop_bus_shelter': (0.48246, 0.23147, False),
                'env_prop_parklet': (0.52998, 0.34724, False),
                'env_prop_signal_mast': (0.68978, 0.13718, False),
            }
            for aid, (ex, ey, safe) in expected_meshy_roots.items():
                with self.subTest(meshy_asset=aid):
                    rec = meshy_measured[aid]
                    self.assertAlmostEqual(rec['rootXY'][0], ex, places=4)
                    self.assertAlmostEqual(rec['rootXY'][1], ey, places=4)
                    self.assertEqual(rec['pureTranslationTo0125Safe'], safe)
                    self.assertGreaterEqual(min(rec['marginsPx'].values()), 4.0)

    def _target_records(self) -> list[dict]:
        cat = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
        return [
            e["record"]
            for e in cat["entries"]
            if e["record"].get("runtimePath") and e["record"]["assetId"].startswith(UPGRADED_PREFIXES)
        ]

    def test_all_36_environment_candidates_match_catalog_dimensions_and_non_clipping(self) -> None:
        records = self._target_records()
        self.assertEqual(len(records), 36)
        for rec in records:
            aid = rec["assetId"]
            cand = CAND_DIR / rec["runtimePath"]
            self.assertTrue(cand.is_file(), f"Missing candidate: {cand}")
            im = Image.open(cand).convert("RGBA")
            expected_sz = (rec["dimensions"]["width"], rec["dimensions"]["height"])
            self.assertEqual(im.size, expected_sz, f"{aid} size {im.size} != {expected_sz}")
            self.assertIsNotNone(im.getbbox(), f"{aid} is blank")
            if aid.startswith(NON_CLIPPED_PREFIXES) and aid not in BORDER_EXEMPT:
                alpha = np.asarray(im)[..., 3]
                border_max = max(
                    int(alpha[0].max()),
                    int(alpha[-1].max()),
                    int(alpha[:, 0].max()),
                    int(alpha[:, -1].max()),
                )
                self.assertLessEqual(border_max, 12, f"{aid} clips border (alpha={border_max})")

    def test_provenance_valid_and_prohibited_reference_confirmed(self) -> None:
        prov_path = ENV_DIR / "provenance.json"
        self.assertTrue(prov_path.is_file(), "Missing art/environment/provenance.json")
        prov = json.loads(prov_path.read_text(encoding="utf-8"))
        self.assertEqual(prov["decisionId"], "D-133")
        self.assertTrue(prov["prohibitedReferenceConfirmed"])
        self.assertEqual(prov["upgradedAssetCount"], 36)
        for prop, meta in prov["meshyHeroProps"].items():
            glb = REPO_ROOT / meta["glbFile"]
            self.assertTrue(glb.is_file(), f"Missing GLB for {prop}")
            self.assertEqual(sha256_file(glb), meta["glbSha256"])

    def test_shipping_adoption_state_matches_provenance(self) -> None:
        prov = json.loads((ENV_DIR / "provenance.json").read_text(encoding="utf-8"))
        if prov["familyStatus"] != "ADOPTED":
            return
        rt_dir = REPO_ROOT / "Sources/SurveillanceCore/Resources/RuntimeAssets"
        atlases = [
            REPO_ROOT / "App/Assets.xcassets/sf_environment_core.spriteatlas",
            REPO_ROOT / "App/Assets.xcassets/sf_environment_props.spriteatlas",
            REPO_ROOT / "App/Assets.xcassets/surveillance_ui.spriteatlas",
            REPO_ROOT / "App/Assets.xcassets/captain.spriteatlas",
        ]
        for rec in self._target_records():
            aid = rec["assetId"]
            cand = CAND_DIR / rec["runtimePath"]
            rt = rt_dir / rec["runtimePath"]
            self.assertEqual(sha256_file(cand), rec["sha256"], f"{aid} catalog mismatch")
            self.assertEqual(sha256_file(rt), rec["sha256"], f"{aid} RuntimeAssets mismatch")
            matched_atlas = [a / f"{aid}.png" for a in atlases if (a / f"{aid}.png").is_file()]
            self.assertTrue(matched_atlas, f"No spriteatlas entry found for {aid}")
            for ap in matched_atlas:
                self.assertEqual(sha256_file(ap), rec["sha256"], f"{aid} atlas mismatch at {ap}")


if __name__ == "__main__":
    unittest.main()
