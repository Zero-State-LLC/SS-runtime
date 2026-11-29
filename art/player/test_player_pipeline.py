#!/usr/bin/env python3
"""TDD reproducibility, registration, and provenance tests for the Player source pipeline (D-129 / BP-002).

Seams verified (agreed in 2026-11-28 grilling Q8):
  - Reproducibility: identical Blender recipe + inputs produce bit-identical SHA-256 PNGs.
  - Registration: 256x256 RGBA (@4x of 64x64 logical), non-blank, feet grounded at (128, 224)
    (anchor (32, 56) * 4) with clean bottom margin and non-empty opaque silhouette.
  - Provenance: `provenance.json` satisfies visual-production.md §4 and BP-002 export records.
"""
from __future__ import annotations

import hashlib
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

from PIL import Image

ART_DIR = Path(__file__).resolve().parent
RENDER_SCRIPT = ART_DIR / "render_player.py"
PROVENANCE_PATH = ART_DIR / "provenance.json"
DEFAULT_BLENDER = Path(os.environ.get("BLENDER_BIN", str(Path.home() / "tools/blender-4.2/blender")))


def sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


class PlayerPipelineTests(unittest.TestCase):
    def test_provenance_record_meets_visual_production_section4_and_bp002(self) -> None:
        self.assertTrue(PROVENANCE_PATH.is_file(), f"Missing {PROVENANCE_PATH}")
        data = json.loads(PROVENANCE_PATH.read_text())
        required = [
            "schemaVersion",
            "decisionId",
            "creator",
            "creationDate",
            "tool",
            "toolVersion",
            "meshyTaskId",
            "meshyModel",
            "license",
            "commercialUseBasis",
            "prohibitedReferenceConfirmed",
            "logicalCanvas",
            "texturePixels",
            "groundAnchorLogical",
            "groundAnchorPixels",
            "sourceMasterFile",
            "sourceMasterSha256",
            "turnaroundReferenceFile",
            "turnaroundReferenceSha256",
        ]
        for field in required:
            self.assertIn(field, data, f"Missing required provenance field: {field}")
        self.assertEqual(data["decisionId"], "D-129")
        self.assertTrue(data["prohibitedReferenceConfirmed"])
        self.assertEqual(data["logicalCanvas"], {"width": 64, "height": 64})
        self.assertEqual(data["texturePixels"], {"width": 256, "height": 256})
        self.assertEqual(data["groundAnchorLogical"], {"x": 32, "y": 56})
        self.assertEqual(data["groundAnchorPixels"], {"x": 128, "y": 224})
        self.assertEqual(len(data["sourceMasterSha256"]), 64)

    def test_blender_south_idle_export_is_bit_reproducible_and_grounded(self) -> None:
        self.assertTrue(DEFAULT_BLENDER.is_file(), f"Missing Blender binary at {DEFAULT_BLENDER}")
        self.assertTrue(RENDER_SCRIPT.is_file(), f"Missing render script at {RENDER_SCRIPT}")
        with tempfile.TemporaryDirectory() as tmp1, tempfile.TemporaryDirectory() as tmp2:
            out1 = Path(tmp1) / "actor_player_idle_s_01@4x.png"
            out2 = Path(tmp2) / "actor_player_idle_s_01@4x.png"
            for out_path in (out1, out2):
                cmd = [
                    str(DEFAULT_BLENDER),
                    "--background",
                    "--factory-startup",
                    "--python-exit-code", "1",
                    "--python", str(RENDER_SCRIPT),
                    "--",
                    "--mode", "gate-p",
                    "--output", str(out_path),
                ]
                proc = subprocess.run(cmd, capture_output=True, text=True, timeout=180)
                self.assertEqual(proc.returncode, 0, f"Blender failed:\n{proc.stdout}\n{proc.stderr}")
                self.assertTrue(out_path.is_file(), f"Expected rendered sprite at {out_path}")

            self.assertEqual(
                sha256_file(out1),
                sha256_file(out2),
                "Same Blender recipe + inputs must produce bit-identical SHA-256 PNGs",
            )

            im = Image.open(out1).convert("RGBA")
            self.assertEqual(im.size, (256, 256))
            # Check opaque character silhouette (alpha >= 180) so soft ground contact shadow
            # below the boot soles does not skew foot-contact measurement.
            solid_mask = im.split()[3].point(lambda a: 255 if a >= 180 else 0)
            bbox = solid_mask.getbbox()
            self.assertIsNotNone(bbox, "Rendered sprite must not be blank")
            left, top, right, bottom = bbox
            # Boot soles must land near y=224 (anchor 56 * 4) within +-14 px, centered near x=128.
            self.assertGreaterEqual(bottom, 214, f"Feet too high (bottom={bottom}, expected ~224)")
            self.assertLessEqual(bottom, 240, f"Feet too low (bottom={bottom}, expected ~224)")
            center_x = (left + right) / 2.0
            self.assertLessEqual(abs(center_x - 128.0), 16.0, f"Character off-center horizontally ({center_x})")

    def test_complete_204_frame_player_family_matches_clip_metadata_002_and_is_distinct(self) -> None:
        """Slices 5 & 6 (#270, #271): all 9 clips x 4 distinct non-mirrored facings (204 frames)."""
        from PIL import ImageOps
        import numpy as np

        family_dir = ART_DIR / "candidates" / "family"
        clip_meta_path = (
            ART_DIR.parent.parent
            / "Sources"
            / "SurveillanceCore"
            / "Resources"
            / "contracts"
            / "clip-metadata-002.json"
        )
        clips = [
            c
            for c in json.loads(clip_meta_path.read_text())["clips"]
            if c["clipId"].startswith("player_")
        ]
        self.assertEqual(len(clips), 9)

        total_frames = 0
        for clip in clips:
            clip_id = clip["clipId"]
            by_dir: dict[str, list[str]] = {}
            for fid in clip["frameIds"]:
                parts = fid.split("_")
                facing = parts[-2]
                png_path = family_dir / f"{fid}@4x.png"
                self.assertTrue(png_path.is_file(), f"Missing rendered family frame: {png_path}")
                im = Image.open(png_path).convert("RGBA")
                self.assertEqual(im.size, (256, 256), f"{fid} must be 256x256")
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
                    f"{fid} clips the 256x256 canvas border (max border alpha={border_max})",
                )
                by_dir.setdefault(facing, []).append(sha256_file(png_path))
                total_frames += 1

            # Every frame inside a clip+facing must be genuinely distinct (BP-003: zero duplicated frames).
            for facing, hashes in by_dir.items():
                self.assertEqual(
                    len(set(hashes)),
                    len(hashes),
                    f"{clip_id} ({facing}) contains duplicate frames ({len(set(hashes))}/{len(hashes)} unique)",
                )

        self.assertEqual(total_frames, 204)

        # Verify 4 neutral facings are distinct and East is NOT a horizontal mirror of West (asymmetric gear).
        idle_hashes = {
            d: sha256_file(family_dir / f"actor_player_idle_{d}_01@4x.png")
            for d in ("n", "e", "s", "w")
        }
        self.assertEqual(len(set(idle_hashes.values())), 4, "All 4 facings must be distinct")

        im_e = np.asarray(Image.open(family_dir / "actor_player_idle_e_01@4x.png").convert("RGBA"), dtype=np.int16)
        im_w_flipped = np.asarray(
            ImageOps.mirror(Image.open(family_dir / "actor_player_idle_w_01@4x.png").convert("RGBA")),
            dtype=np.int16,
        )
        mean_abs_diff = float(np.abs(im_e - im_w_flipped).mean())
        self.assertGreater(
            mean_abs_diff,
            1.0,
            f"East facing appears mirrored from West (mean_abs_diff={mean_abs_diff:.3f}); asymmetric gear must be authored",
        )

    def test_shipping_player_bundle_and_catalog_match_adopted_family(self) -> None:
        """Slice 7 (#272): shipping RuntimeAssets, player.spriteatlas, and asset-catalog-001 match adopted 204 frames."""
        family_dir = ART_DIR / "candidates" / "family"
        repo_root = ART_DIR.parents[1]
        runtime_assets = repo_root / "Sources" / "SurveillanceCore" / "Resources" / "RuntimeAssets"
        sprite_atlas = repo_root / "App" / "Assets.xcassets" / "player.spriteatlas"
        catalog_path = repo_root / "Sources" / "SurveillanceCore" / "Resources" / "contracts" / "asset-catalog-001.json"
        catalog_hashes = {
            e["record"]["assetId"]: e["record"]["sha256"]
            for e in json.loads(catalog_path.read_text(encoding="utf-8"))["entries"]
            if e["record"]["assetId"].startswith("actor_player_")
        }
        self.assertEqual(len(catalog_hashes), 204)
        for fid, expected_hash in catalog_hashes.items():
            cand = family_dir / f"{fid}@4x.png"
            rt = runtime_assets / f"{fid}@4x.png"
            atlas = sprite_atlas / f"{fid}.png"
            self.assertEqual(sha256_file(cand), expected_hash, f"Candidate hash mismatch for {fid}")
            self.assertEqual(sha256_file(rt), expected_hash, f"RuntimeAssets hash mismatch for {fid}")
            self.assertEqual(sha256_file(atlas), expected_hash, f"player.spriteatlas hash mismatch for {fid}")


if __name__ == "__main__":
    unittest.main()
