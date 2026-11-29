#!/usr/bin/env python3
"""TDD verification suite for the D-133 Environment Fidelity upgrade (36 upgraded env_* assets)."""
from __future__ import annotations

import hashlib
import json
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
