#!/usr/bin/env python3
"""Negative proofs for the built-app graphics validator (#304)."""
import hashlib
import json
from pathlib import Path
import struct
import tempfile
import unittest

from validate_shipping_assets import ShippingAssetError, validate


class ShippingAssetTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.app = Path(self.temp.name) / "Example.app"
        self.bundle = self.app / "Example_Core.bundle"
        (self.bundle / "contracts").mkdir(parents=True)
        (self.bundle / "RuntimeAssets").mkdir()
        # Only the header is interpreted by the validator; bytes are bound to
        # the admitted catalog hash, not claimed to be a decoded image here.
        self.png = b"\x89PNG\r\n\x1a\n" + b"\x00\x00\x00\rIHDR" + struct.pack(">II", 384, 384)
        self.image = self.bundle / "RuntimeAssets/player@4x.png"
        self.image.write_bytes(self.png)
        self.catalog = self.bundle / "contracts/asset-catalog-001.json"
        self.data = {"entries": [{"admissionDecision": "originalAccepted", "record": {
            "assetId": "player", "runtimePath": "player@4x.png",
            "sha256": hashlib.sha256(self.png).hexdigest(),
            "dimensions": {"width": 384, "height": 384}}}]}
        self.save()

    def save(self):
        self.catalog.write_text(json.dumps(self.data))

    def test_actual_bundle_succeeds(self):
        self.assertEqual(validate(self.app)["pngsValidated"], 1)

    def test_stripped_shipping_png_is_rejected_even_with_source_elsewhere(self):
        (self.app.parent / "player@4x.png").write_bytes(self.png)
        self.image.unlink()
        with self.assertRaisesRegex(ShippingAssetError, "missing player@4x.png"):
            validate(self.app)

    def test_corrupted_bytes_fail(self):
        self.image.write_bytes(self.png + b"mutation")
        with self.assertRaisesRegex(ShippingAssetError, "hash mismatch"):
            validate(self.app)

    def test_dimensions_fail_independently_of_hash(self):
        self.data["entries"][0]["record"]["dimensions"]["width"] = 128
        self.save()
        with self.assertRaisesRegex(ShippingAssetError, "dimension mismatch"):
            validate(self.app)

    def test_non_png_payload_with_matching_hash_is_rejected(self):
        self.image.write_bytes(b"not an image")
        self.data["entries"][0]["record"]["sha256"] = hashlib.sha256(b"not an image").hexdigest()
        self.save()
        with self.assertRaisesRegex(ShippingAssetError, "invalid PNG"):
            validate(self.app)

    def test_empty_catalog_rejected(self):
        self.data["entries"] = []
        self.save()
        with self.assertRaisesRegex(ShippingAssetError, "no delivered PNGs"):
            validate(self.app)

    def test_ambiguous_catalogs_rejected(self):
        duplicate = self.app / "Other.bundle/contracts"
        duplicate.mkdir(parents=True)
        (duplicate / self.catalog.name).write_text(self.catalog.read_text())
        with self.assertRaisesRegex(ShippingAssetError, "found 2"):
            validate(self.app)

    def test_unadmitted_png_rejected(self):
        self.data["entries"][0]["admissionDecision"] = "sfCandidate"
        self.save()
        with self.assertRaisesRegex(ShippingAssetError, "non-admitted PNG"):
            validate(self.app)

    def test_project_runs_validator_without_shipping_deletion(self):
        project = (Path(__file__).resolve().parent.parent / "project.yml").read_text()
        self.assertIn('scripts/validate_shipping_assets.py', project)
        self.assertNotIn("-name '*.png' -delete", project)
        self.assertNotIn("Strip Duplicate RuntimeAssets PNGs", project)

    def test_ci_shipping_build_validates_delivered_graphics_and_keeps_evidence(self):
        workflow = (Path(__file__).resolve().parent.parent / ".github/workflows/ci.yml").read_text()
        shipping = workflow.split("- name: Verify shipping Release build without test hooks", 1)[1].split(
            "- name: Build and test SSRuntime for iOS Simulator", 1)[0]
        self.assertIn('python3 -B scripts/validate_shipping_assets.py "$app_dir"', shipping)
        self.assertNotIn('test "$png_count" -eq 0', shipping)
        self.assertIn('test "$m4a_count" -eq 38', shipping)
        self.assertIn('test "$autopilot_syms" -eq 0', shipping)
        self.assertIn('/tmp/xcodebuild-shipping.log', workflow.split('path: |', 1)[1])
        self.assertIn('/tmp/ss-upgrade-ui-probe', workflow.split('path: |', 1)[1])


if __name__ == "__main__":
    unittest.main()
