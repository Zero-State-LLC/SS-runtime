#!/usr/bin/env python3
"""TDD verification suite for the D-130 Municipal Camera family (16 frames, 6 clips, 4 damage tiers)."""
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

ART_DIR = Path(__file__).resolve().parent
REPO_ROOT = ART_DIR.parents[1]
MASTER_BLEND = ART_DIR / "camera_master.blend"
RENDER_SCRIPT = ART_DIR / "render_camera.py"
PROVENANCE_PATH = ART_DIR / "provenance.json"
FAMILY_DIR = ART_DIR / "candidates" / "family"
CLIP_METADATA_PATH = (
    REPO_ROOT / "Sources" / "SurveillanceCore" / "Resources" / "contracts" / "clip-metadata-002.json"
)
DEFAULT_BLENDER = Path(os.environ.get("BLENDER_BIN", str(Path.home() / "tools/blender-4.2/blender")))


def sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


class CameraPipelineTests(unittest.TestCase):
    def test_provenance_records_required_d130_metadata(self) -> None:
        self.assertTrue(PROVENANCE_PATH.is_file(), f"Missing provenance file: {PROVENANCE_PATH}")
        data = json.loads(PROVENANCE_PATH.read_text(encoding="utf-8"))
        for key in (
            "schemaVersion",
            "decisionId",
            "creator",
            "creationDate",
            "tool",
            "toolVersion",
            "license",
            "commercialUseBasis",
            "prohibitedReferenceConfirmed",
            "sourceMasterFile",
            "sourceMasterSha256",
            "familyFrameCount",
        ):
            self.assertIn(key, data, f"Missing required provenance key: {key}")
        self.assertTrue(data["prohibitedReferenceConfirmed"])
        self.assertEqual(data["familyFrameCount"], 16)
        self.assertTrue(MASTER_BLEND.is_file(), f"Missing Blender master: {MASTER_BLEND}")
        self.assertEqual(sha256_file(MASTER_BLEND), data["sourceMasterSha256"])

    def test_blender_operational_idle_export_is_bit_reproducible_and_grounded(self) -> None:
        self.assertTrue(DEFAULT_BLENDER.is_file(), f"Missing Blender binary at {DEFAULT_BLENDER}")
        self.assertTrue(MASTER_BLEND.is_file(), f"Missing Blender master: {MASTER_BLEND}")
        self.assertTrue(RENDER_SCRIPT.is_file(), f"Missing render script: {RENDER_SCRIPT}")
        with tempfile.TemporaryDirectory() as tmp:
            out1 = Path(tmp) / "cam1.png"
            out2 = Path(tmp) / "cam2.png"
            for out in (out1, out2):
                subprocess.run(
                    [
                        str(DEFAULT_BLENDER),
                        "--background",
                        "--factory-startup",
                        "--python-exit-code",
                        "1",
                        "--python",
                        str(RENDER_SCRIPT),
                        "--",
                        "--mode",
                        "single",
                        "--clip",
                        "operationalIdle",
                        "--frame",
                        "1",
                        "--output",
                        str(out),
                    ],
                    check=True,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.PIPE,
                )
            self.assertEqual(sha256_file(out1), sha256_file(out2), "Blender export must be bit-identical")
            im = Image.open(out1).convert("RGBA")
            self.assertEqual(im.size, (256, 384))
            bbox = im.getbbox()
            self.assertIsNotNone(bbox)
            # Grounded near anchor y=352 (logical y=88/96), never floating or clipping bottom.
            self.assertGreaterEqual(bbox[3], 338, f"Camera base floating too high: bbox={bbox}")
            self.assertLessEqual(bbox[3], 376, f"Camera base too close to bottom edge: bbox={bbox}")

    def test_complete_16_frame_camera_family_matches_clip_metadata_002_and_has_4_distinct_tiers(self) -> None:
        clips = [
            c
            for c in json.loads(CLIP_METADATA_PATH.read_text(encoding="utf-8"))["clips"]
            if c["clipId"].startswith("camera_")
        ]
        self.assertEqual(len(clips), 6)

        total_frames = 0
        for clip in clips:
            hashes: list[str] = []
            for fid in clip["frameIds"]:
                png_path = FAMILY_DIR / f"{fid}@4x.png"
                self.assertTrue(png_path.is_file(), f"Missing rendered camera frame: {png_path}")
                im = Image.open(png_path).convert("RGBA")
                self.assertEqual(im.size, (256, 384), f"{fid} must be 256x384")
                self.assertIsNotNone(im.getbbox(), f"{fid} must not be blank")
                alpha = np.asarray(im)[..., 3]
                border_max = max(
                    int(alpha[0].max()),
                    int(alpha[-1].max()),
                    int(alpha[:, 0].max()),
                    int(alpha[:, -1].max()),
                )
                self.assertLessEqual(
                    border_max,
                    10,
                    f"{fid} clips the 256x384 canvas border (max border alpha={border_max})",
                )
                hashes.append(sha256_file(png_path))
                total_frames += 1
            self.assertEqual(
                len(set(hashes)),
                len(hashes),
                f"{clip['clipId']} contains duplicate frames ({len(set(hashes))}/{len(hashes)} unique)",
            )
        self.assertEqual(total_frames, 16)

        # BP-004: All 4 persistent damage tiers must be unmistakably distinct visually.
        tier_files = {
            "operational": FAMILY_DIR / "actor_camera_operationalIdle_none_01@4x.png",
            "damaged": FAMILY_DIR / "actor_camera_hit_none_02@4x.png",
            "critical": FAMILY_DIR / "actor_camera_criticalEnter_none_03@4x.png",
            "destroyed": FAMILY_DIR / "actor_camera_destroyedIdle_none_01@4x.png",
        }
        arrays = {k: np.asarray(Image.open(p).convert("RGBA"), dtype=np.int16) for k, p in tier_files.items()}
        pairs = [
            ("operational", "damaged"),
            ("damaged", "critical"),
            ("critical", "destroyed"),
            ("operational", "destroyed"),
        ]
        for a, b in pairs:
            diff = float(np.abs(arrays[a] - arrays[b]).mean())
            self.assertGreater(diff, 0.35, f"Persistent states {a} vs {b} are too visually similar (diff={diff:.3f})")

    def test_shipping_camera_bundle_and_catalog_match_adopted_family(self) -> None:
        """D-130 BP-006: shipping RuntimeAssets, surveillance_ui.spriteatlas, and asset-catalog-001 match adopted 16 frames."""
        runtime_assets = REPO_ROOT / "Sources" / "SurveillanceCore" / "Resources" / "RuntimeAssets"
        sprite_atlas = REPO_ROOT / "App" / "Assets.xcassets" / "surveillance_ui.spriteatlas"
        catalog_path = REPO_ROOT / "Sources" / "SurveillanceCore" / "Resources" / "contracts" / "asset-catalog-001.json"
        catalog_hashes = {
            e["record"]["assetId"]: e["record"]["sha256"]
            for e in json.loads(catalog_path.read_text(encoding="utf-8"))["entries"]
            if e["record"]["assetId"].startswith("actor_camera_")
        }
        self.assertEqual(len(catalog_hashes), 16)
        for fid, expected_hash in catalog_hashes.items():
            cand = FAMILY_DIR / f"{fid}@4x.png"
            rt = runtime_assets / f"{fid}@4x.png"
            atlas = sprite_atlas / f"{fid}.png"
            self.assertEqual(sha256_file(cand), expected_hash, f"Candidate hash mismatch for {fid}")
            self.assertEqual(sha256_file(rt), expected_hash, f"RuntimeAssets hash mismatch for {fid}")
            self.assertEqual(sha256_file(atlas), expected_hash, f"surveillance_ui.spriteatlas hash mismatch for {fid}")


if __name__ == "__main__":
    unittest.main()
