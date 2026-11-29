#!/usr/bin/env python3
"""TDD verification suite for the D-131 5 Standard Enemy families (520 frames total, 256x256 @4x)."""
from __future__ import annotations

import hashlib
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
import numpy as np
from PIL import Image

ENEMIES_DIR = Path(__file__).resolve().parent
REPO_ROOT = ENEMIES_DIR.parents[1]
RENDER_SCRIPT = ENEMIES_DIR / "render_enemy.py"
CLIP_METADATA_PATH = (
    REPO_ROOT / "Sources" / "SurveillanceCore" / "Resources" / "contracts" / "clip-metadata-002.json"
)
DEFAULT_BLENDER = Path(os.environ.get("BLENDER_BIN", str(Path.home() / "tools/blender-4.2/blender")))
ACTORS = (
    "autonomousInformant",
    "cableCarCorrelator",
    "fogAnalyticsCloud",
    "sutroSignalWitch",
    "victorianVendor",
)


def sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


class StandardEnemyPipelineTests(unittest.TestCase):
    def test_all_5_enemies_have_valid_provenance_and_masters(self) -> None:
        for actor in ACTORS:
            prov_path = ENEMIES_DIR / actor / "provenance.json"
            self.assertTrue(prov_path.is_file(), f"Missing provenance for {actor}")
            data = json.loads(prov_path.read_text(encoding="utf-8"))
            self.assertTrue(data["prohibitedReferenceConfirmed"])
            master = ENEMIES_DIR / actor / f"{actor}_master.blend"
            self.assertTrue(master.is_file(), f"Missing Blender master for {actor}")
            self.assertEqual(sha256_file(master), data["sourceMasterSha256"])

    def test_bit_identical_reproducibility_sample(self) -> None:
        self.assertTrue(DEFAULT_BLENDER.is_file())
        with tempfile.TemporaryDirectory() as tmp:
            out1 = Path(tmp) / "e1.png"
            out2 = Path(tmp) / "e2.png"
            for out in (out1, out2):
                subprocess.run(
                    [
                        str(DEFAULT_BLENDER), "--background", "--factory-startup", "--python-exit-code", "1",
                        "--python", str(RENDER_SCRIPT), "--",
                        "--actor", "autonomousInformant", "--facing", "s", "--mode", "single",
                        "--clip", "idle", "--frame", "1", "--output", str(out),
                    ],
                    check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                )
            self.assertEqual(sha256_file(out1), sha256_file(out2))

    def test_all_520_frames_match_clip_metadata_002_unique_and_non_clipped(self) -> None:
        cm = json.loads(CLIP_METADATA_PATH.read_text(encoding="utf-8"))
        total_frames = 0
        for actor in ACTORS:
            family_dir = ENEMIES_DIR / actor / "candidates" / "family"
            clips = [c for c in cm["clips"] if c["frameIds"][0].startswith(f"actor_{actor}_")]
            self.assertGreaterEqual(len(clips), 5, f"Expected >=5 clips for {actor}")
            for clip in clips:
                by_dir: dict[str, list[str]] = {}
                for fid in clip["frameIds"]:
                    facing = fid.split("_")[-2]
                    png = family_dir / f"{fid}@4x.png"
                    self.assertTrue(png.is_file(), f"Missing frame: {png}")
                    im = Image.open(png).convert("RGBA")
                    self.assertEqual(im.size, (256, 256))
                    self.assertIsNotNone(im.getbbox())
                    alpha = np.asarray(im)[..., 3]
                    border_max = max(int(alpha[0].max()), int(alpha[-1].max()), int(alpha[:, 0].max()), int(alpha[:, -1].max()))
                    self.assertLessEqual(border_max, 12, f"{fid} clips 256x256 border (alpha={border_max})")
                    by_dir.setdefault(facing, []).append(sha256_file(png))
                    total_frames += 1
                for facing, hashes in by_dir.items():
                    self.assertEqual(len(set(hashes)), len(hashes), f"Duplicate frames in {clip['clipId']} ({facing})")
            idle_hashes = {sha256_file(family_dir / f"actor_{actor}_idle_{d}_01@4x.png") for d in ("n", "e", "s", "w")}
            self.assertEqual(len(idle_hashes), 4, f"{actor} must have 4 distinct neutral facings")
        self.assertEqual(total_frames, 520)

    def test_shipping_standard_enemies_match_adopted_520_frames(self) -> None:
        runtime_assets = REPO_ROOT / "Sources" / "SurveillanceCore" / "Resources" / "RuntimeAssets"
        sprite_atlas = REPO_ROOT / "App" / "Assets.xcassets" / "enemies_standard.spriteatlas"
        catalog_path = REPO_ROOT / "Sources" / "SurveillanceCore" / "Resources" / "contracts" / "asset-catalog-001.json"
        prefixes = tuple(f"actor_{a}_" for a in ACTORS)
        catalog_hashes = {
            e["record"]["assetId"]: e["record"]["sha256"]
            for e in json.loads(catalog_path.read_text(encoding="utf-8"))["entries"]
            if e["record"]["assetId"].startswith(prefixes)
        }
        self.assertEqual(len(catalog_hashes), 520)
        for fid, expected_hash in catalog_hashes.items():
            actor = fid.split("_")[1]
            cand = ENEMIES_DIR / actor / "candidates" / "family" / f"{fid}@4x.png"
            rt = runtime_assets / f"{fid}@4x.png"
            atlas = sprite_atlas / f"{fid}.png"
            self.assertEqual(sha256_file(cand), expected_hash)
            self.assertEqual(sha256_file(rt), expected_hash)
            self.assertEqual(sha256_file(atlas), expected_hash)


if __name__ == "__main__":
    unittest.main()
