#!/usr/bin/env python3
"""TDD verification suite for the D-132 Elite (164f @ 320x320) & Boss (220f @ 384x384) families (384 frames total)."""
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
RENDER_SCRIPT = ENEMIES_DIR / "render_elite_boss.py"
CLIP_METADATA_PATH = (
    REPO_ROOT / "Sources" / "SurveillanceCore" / "Resources" / "contracts" / "clip-metadata-002.json"
)
DEFAULT_BLENDER = Path(os.environ.get("BLENDER_BIN", str(Path.home() / "tools/blender-4.2/blender")))

ACTOR_SPECS = {
    "improperSearchDaemon": {
        "size": (320, 320),
        "expected_frames": 164,
        "neutral_clip": "pursuit",
        "atlas": "enemies_standard.spriteatlas",
    },
    "algorithmicModerate": {
        "size": (384, 384),
        "expected_frames": 220,
        "neutral_clip": "idle",
        "atlas": "captain.spriteatlas",
    },
}


def sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


class EliteBossPipelineTests(unittest.TestCase):
    def test_elite_and_boss_have_valid_provenance_and_masters(self) -> None:
        for actor, spec in ACTOR_SPECS.items():
            prov_path = ENEMIES_DIR / actor / "provenance.json"
            self.assertTrue(prov_path.is_file(), f"Missing provenance for {actor}")
            data = json.loads(prov_path.read_text(encoding="utf-8"))
            self.assertEqual(data["decisionId"], "D-132")
            self.assertTrue(data["prohibitedReferenceConfirmed"])
            self.assertEqual(data["familyFrameCount"], spec["expected_frames"])
            master = ENEMIES_DIR / actor / f"{actor}_master.blend"
            self.assertTrue(master.is_file(), f"Missing Blender master for {actor}")
            self.assertEqual(sha256_file(master), data["sourceMasterSha256"])

    def test_bit_identical_reproducibility_sample(self) -> None:
        self.assertTrue(DEFAULT_BLENDER.is_file())
        with tempfile.TemporaryDirectory() as tmp:
            out1 = Path(tmp) / "eb1.png"
            out2 = Path(tmp) / "eb2.png"
            for out in (out1, out2):
                subprocess.run(
                    [
                        str(DEFAULT_BLENDER), "--background", "--factory-startup", "--python-exit-code", "1",
                        "--python", str(RENDER_SCRIPT), "--",
                        "--actor", "improperSearchDaemon", "--facing", "s", "--mode", "single",
                        "--clip", "pursuit", "--frame", "1", "--output", str(out),
                    ],
                    check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                )
            self.assertEqual(sha256_file(out1), sha256_file(out2))

    def test_all_384_frames_match_clip_metadata_002_unique_and_non_clipped(self) -> None:
        cm = json.loads(CLIP_METADATA_PATH.read_text(encoding="utf-8"))
        total_frames = 0
        for actor, spec in ACTOR_SPECS.items():
            family_dir = ENEMIES_DIR / actor / "candidates" / "family"
            clips = [c for c in cm["clips"] if c["frameIds"][0].startswith(f"actor_{actor}_")]
            self.assertGreaterEqual(len(clips), 8, f"Expected >=8 clips for {actor}")
            actor_count = 0
            for clip in clips:
                by_dir: dict[str, list[str]] = {}
                for fid in clip["frameIds"]:
                    facing = fid.split("_")[-2]
                    png = family_dir / f"{fid}@4x.png"
                    self.assertTrue(png.is_file(), f"Missing frame: {png}")
                    im = Image.open(png).convert("RGBA")
                    self.assertEqual(im.size, spec["size"], f"{fid} size mismatch: {im.size}")
                    self.assertIsNotNone(im.getbbox())
                    alpha = np.asarray(im)[..., 3]
                    border_max = max(
                        int(alpha[0].max()),
                        int(alpha[-1].max()),
                        int(alpha[:, 0].max()),
                        int(alpha[:, -1].max()),
                    )
                    self.assertLessEqual(
                        border_max,
                        12,
                        f"{fid} clips {spec['size'][0]}x{spec['size'][1]} border (alpha={border_max})",
                    )
                    by_dir.setdefault(facing, []).append(sha256_file(png))
                    actor_count += 1
                    total_frames += 1
                for facing, hashes in by_dir.items():
                    self.assertEqual(
                        len(set(hashes)),
                        len(hashes),
                        f"Duplicate frames in {clip['clipId']} ({facing})",
                    )
            self.assertEqual(actor_count, spec["expected_frames"])
            neutral = spec["neutral_clip"]
            facing_hashes = {
                sha256_file(family_dir / f"actor_{actor}_{neutral}_{d}_01@4x.png")
                for d in ("n", "e", "s", "w")
            }
            self.assertEqual(len(facing_hashes), 4, f"{actor} must have 4 distinct {neutral} facings")
        self.assertEqual(total_frames, 384)

    def test_shipping_adoption_state_matches_provenance(self) -> None:
        runtime_assets = REPO_ROOT / "Sources" / "SurveillanceCore" / "Resources" / "RuntimeAssets"
        catalog_path = REPO_ROOT / "Sources" / "SurveillanceCore" / "Resources" / "contracts" / "asset-catalog-001.json"
        catalog_entries = {
            e["record"]["assetId"]: e["record"]["sha256"]
            for e in json.loads(catalog_path.read_text(encoding="utf-8"))["entries"]
        }
        for actor, spec in ACTOR_SPECS.items():
            prov = json.loads((ENEMIES_DIR / actor / "provenance.json").read_text(encoding="utf-8"))
            if prov["familyStatus"] != "ADOPTED":
                continue
            prefix = f"actor_{actor}_"
            actor_entries = {k: v for k, v in catalog_entries.items() if k.startswith(prefix)}
            self.assertEqual(len(actor_entries), spec["expected_frames"])
            atlas_dir = REPO_ROOT / "App" / "Assets.xcassets" / spec["atlas"]
            for fid, expected_hash in actor_entries.items():
                cand = ENEMIES_DIR / actor / "candidates" / "family" / f"{fid}@4x.png"
                rt = runtime_assets / f"{fid}@4x.png"
                atlas = atlas_dir / f"{fid}.png"
                self.assertEqual(sha256_file(cand), expected_hash)
                self.assertEqual(sha256_file(rt), expected_hash)
                self.assertEqual(sha256_file(atlas), expected_hash)


if __name__ == "__main__":
    unittest.main()
