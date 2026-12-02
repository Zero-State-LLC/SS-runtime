#!/usr/bin/env python3
"""Synthetic process tests, not qualification of Blender or shipping assets."""
import copy
import hashlib
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
import qualify_environment_export as q


class QualificationTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.repo = self.root / "repo"
        for source in q.SOURCES:
            path = self.repo / source
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("# synthetic source\n")
        catalog = self.repo / q.CATALOG
        catalog.parent.mkdir(parents=True)
        catalog.write_text(json.dumps({"entries": [
            {"admissionDecision": "originalAccepted", "record": {
                "assetId": asset, "productionStatus": "accepted", "runtimePath": asset + "@4x.png",
                "sha256": hashlib.sha256(b"synthetic approved bytes").hexdigest()}}
            for asset in q.ASSETS]}))
        self.artifact = self.root / "artifact"
        self.artifact.mkdir()
        self.renderer = self.artifact / "renderer"
        self.renderer.write_text(f'''#!{sys.executable}
import pathlib, sys
if "--version" in sys.argv:
    print("SYNTHETIC test renderer, not Blender")
else:
    out = pathlib.Path(sys.argv[sys.argv.index("--render-to") + 1])
    mode = pathlib.Path(__file__).with_name("mode").read_text()
    for asset in {q.ASSETS!r}:
        if mode != "missing":
            payload = b"synthetic approved bytes" if mode == "good" else b"wrong output"
            if mode == "second-bad" and out.name == "run-1":
                payload = b"synthetic approved bytes"
            (out / (asset + "@4x.png")).write_bytes(payload)
    if mode == "exit-failure":
        raise SystemExit(7)
''')
        self.renderer.chmod(0o755)
        self.mode = self.artifact / "mode"
        self.mode.write_text("good")
        self.pin = q.measure(self.renderer, self.artifact, self.repo)

    def run_candidate(self, pin=None):
        return q.qualify(self.pin if pin is None else pin, self.renderer, self.artifact,
                         self.root / "evidence", self.repo)

    def test_actual_two_processes_and_report(self):
        report = self.run_candidate()
        self.assertEqual(report["result"], "PINNED_CANDIDATE_REPRODUCES_APPROVED_OUTPUTS")
        self.assertEqual(len(report["runs"]), 2)
        self.assertEqual(json.loads((self.root / "evidence/qualification.json").read_text()), report)

    def test_relative_evidence_outside_repo(self):
        original = Path.cwd()
        try:
            os.chdir(self.root)
            report = q.qualify(self.pin, self.renderer, self.artifact, Path("relative-evidence"), self.repo)
        finally:
            os.chdir(original)
        self.assertEqual(report["result"], "PINNED_CANDIDATE_REPRODUCES_APPROVED_OUTPUTS")
        self.assertTrue((self.root / "relative-evidence/run-2" / (q.ASSETS[0] + "@4x.png")).is_file())
        self.assertFalse((self.repo / "relative-evidence").exists())

    def test_unknown_and_altered_identity_rejected(self):
        for key in ("rendererSHA256", "platform", "dependencies", "sources", "catalogSHA256", "pythonSHA256"):
            with self.subTest(key=key):
                altered = copy.deepcopy(self.pin)
                altered[key] = "unknown"
                with self.assertRaisesRegex(ValueError, "differs"):
                    self.run_candidate(altered)
        with self.assertRaises(ValueError):
            self.run_candidate({})

    def test_real_source_mutation_rejected(self):
        (self.repo / q.SOURCES[1]).write_text("# mutation")
        with self.assertRaisesRegex(ValueError, "differs"):
            self.run_candidate()

    def test_real_renderer_resource_mutation_rejected(self):
        self.mode.write_text("wrong")
        with self.assertRaisesRegex(ValueError, "differs"):
            self.run_candidate()

    def test_stale_directory_rejected(self):
        (self.root / "evidence").mkdir()
        with self.assertRaisesRegex(ValueError, "stale"):
            self.run_candidate()

    def test_bad_outputs_never_qualify(self):
        for mode in ("wrong", "missing", "second-bad", "exit-failure"):
            with self.subTest(mode=mode):
                self.mode.write_text(mode)
                pin = q.measure(self.renderer, self.artifact, self.repo)
                report = q.qualify(pin, self.renderer, self.artifact, self.root / mode, self.repo)
                self.assertEqual(report["result"], "NOT_QUALIFIED")
                self.assertEqual(len(report["runs"]), 2)
                self.assertTrue((self.root / mode / "qualification.json").is_file())

    def test_external_renderer_link_rejected(self):
        (self.artifact / "external").symlink_to(self.repo, target_is_directory=True)
        with self.assertRaisesRegex(ValueError, "external"):
            q.measure(self.renderer, self.artifact, self.repo)

    def test_catalog_cannot_admit_excluded_asset(self):
        path = self.repo / q.CATALOG
        catalog = json.loads(path.read_text())
        catalog["entries"][0]["admissionDecision"] = "excluded"
        path.write_text(json.dumps(catalog))
        pin = q.measure(self.renderer, self.artifact, self.repo)
        with self.assertRaisesRegex(ValueError, "not approved"):
            self.run_candidate(pin)


if __name__ == "__main__":
    unittest.main()
