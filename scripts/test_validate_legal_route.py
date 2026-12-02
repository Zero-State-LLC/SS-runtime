#!/usr/bin/env python3
"""Independent packet mutations. Fixtures model the real exported shape, not gameplay."""
import copy
import hashlib
import json
from pathlib import Path
import struct
import tempfile
import unittest
import zlib

import validate_legal_route as validator


class LegalRouteTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.manifest_path = self.root / "legal-route-manifest.json"
        self.manifest = {
            "schemaVersion": "legal-route-plates-001",
            "status": "CAPTURED_AWAITING_VISIBILITY_AND_OWNER_REVIEW",
            "specificationCommit": validator.SPECIFICATION,
            "scope": "synthetic metadata fixture, not visual evidence",
            "runs": [], "missingMilestones": sorted(validator.MILESTONES - {"success"}),
        }
        for profile in sorted(validator.PROFILES):
            prefix = f"route-{profile}-success"
            plate = {"prefix": prefix, "tick": 3, "milestone": "success", "objectiveNode": "extraction",
                     "outcome": "success", "predicateSatisfied": True, "setupKind": "ordinary-commands",
                     "digest": "b" * 64, "eventTypes": ["playerDamaged", "playerDamaged"],
                     "telegraphOwnerIDs": [], "visibilityQualification": "snapshot predicate only",
                     "backingPixels": "1408x652", "logicalViewport": "704x326",
                     "files": [f"{prefix}-{v}.png" for v in sorted(validator.VARIANTS)]}
            seed = validator.DAILY_SEED if profile == "firstRun" else 1
            run = {"profile": profile, "seed": seed, "upgrade": "ricochetPulse", "tick": 3,
                   "outcome": "success", "digest": "b" * 64, "replayDigest": "b" * 64,
                   "replayFile": f"route-{profile}-replay.json", "scenarioSeeded": False,
                   "plates": [plate], "missingMilestones": self.manifest["missingMilestones"][:]}
            self.manifest["runs"].append(run)
            replay = {"schemaVersion": "runtime-kernel-001", "rulesetVersion": "ss-rules-015",
                      "contentVersion": "civic-seam-content-010", "arenaVersion": "civic-seam-arena-005",
                      "seed": seed, "expectedFinalDigest": "b" * 64,
                      "commands": [{"tick": i, "moveX": 0, "moveY": 0, "dodgePressed": False}
                                   for i in range(1, 4)]}
            self.write_json(self.root / run["replayFile"], replay)
            for name in plate["files"]:
                self.png(name, (352, 163) if "-half-" in name else (1408, 652))
        self.run_record = self.manifest["runs"][0]
        self.plate = self.run_record["plates"][0]
        self.save()

    def write_json(self, path, value):
        path.write_text(json.dumps(value))

    def save(self):
        self.write_json(self.manifest_path, self.manifest)

    def png(self, name, dimensions):
        def chunk(kind, data):
            return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
        width, height = dimensions
        data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
        data += chunk(b"IDAT", zlib.compress((b"\x00" + b"\x40\x80\xc0" * width) * height))
        (self.root / name).write_bytes(data + chunk(b"IEND", b""))

    def reject(self, message):
        self.save()
        with self.assertRaisesRegex(validator.ValidationError, message):
            validator.validate_manifest(self.root)

    def replay_mutation(self, mutate, message):
        path = self.root / self.run_record["replayFile"]
        replay = json.loads(path.read_text())
        mutate(replay)
        self.write_json(path, replay)
        self.reject(message)

    def test_real_shaped_positive_and_hash_identity(self):
        report = validator.validate_manifest(self.root)
        self.assertEqual(report["filesValidated"], 12)
        self.assertEqual(len(report["replaySHA256"]), 3)
        for name, digest in report["imageSHA256"].items():
            self.assertEqual(digest, hashlib.sha256((self.root / name).read_bytes()).hexdigest())
        self.assertIn("No simulation replay", report["limits"])

    def test_historical_first_run_seed(self):
        run = next(r for r in self.manifest["runs"] if r["profile"] == "firstRun")
        run["seed"] = 1
        path = self.root / run["replayFile"]
        replay = json.loads(path.read_text())
        replay["seed"] = 1
        self.write_json(path, replay)
        self.save()
        validator.validate_manifest(self.root)

    def test_arbitrary_seed(self):
        self.run_record["seed"] = 1234567890123456789
        self.reject("profile seed")

    def test_replay_seed_binding(self):
        self.replay_mutation(lambda r: r.update(seed=validator.DAILY_SEED), "replay seed")

    def test_replay_digest_binding(self):
        self.replay_mutation(lambda r: r.update(expectedFinalDigest="a" * 64), "expectedFinalDigest")

    def test_run_digest_binding(self):
        self.run_record["replayDigest"] = "a" * 64
        self.reject("digest != replayDigest")

    def test_contiguous_ticks(self):
        self.replay_mutation(lambda r: r["commands"][1].update(tick=3), "not sequential")

    def test_first_tick_one(self):
        self.replay_mutation(lambda r: r["commands"][0].update(tick=2), "not sequential")

    def test_incomplete_tick_log(self):
        self.replay_mutation(lambda r: r["commands"].pop(), "incomplete")

    def test_command_bounds(self):
        self.replay_mutation(lambda r: r["commands"][0].update(moveX=32768), "integer outside")

    def test_bool_is_not_tick(self):
        self.replay_mutation(lambda r: r["commands"][0].update(tick=True), "integer outside")

    def test_duplicate_milestone(self):
        self.run_record["plates"].append(copy.deepcopy(self.plate))
        self.reject("duplicate milestone")

    def test_duplicate_profile(self):
        self.manifest["runs"][1]["profile"] = self.run_record["profile"]
        self.reject("duplicate profile")

    def test_setup_kind(self):
        self.plate["setupKind"] = "scenario-seeded"
        self.reject("setupKind")

    def test_nonterminal_run(self):
        self.run_record["outcome"] = "playing"
        self.reject("run must be terminal")

    def test_terminal_milestone_binding(self):
        self.run_record["outcome"] = self.plate["outcome"] = "failure"
        self.reject("terminal outcome")

    def test_terminal_tick_binding(self):
        self.plate["tick"] = 2
        self.reject("terminal plate tick")

    def test_terminal_digest_binding(self):
        self.plate["digest"] = "c" * 64
        self.reject("terminal plate digest")

    def test_boss_owner_binding(self):
        self.plate.update(milestone="boss-combat", bossID="123", telegraphOwnerIDs=["456"])
        self.reject("bossID")

    def test_camera_event(self):
        self.plate["milestone"] = "camera-destruction"
        self.reject("cameraDestroyed")

    def test_variants_each_plate(self):
        self.plate["files"].pop()
        self.reject("four distinct")

    def test_cross_plate_reuse(self):
        other = self.manifest["runs"][1]["plates"][0]
        other["files"] = self.plate["files"][:]
        other["prefix"] = self.plate["prefix"]
        self.reject("reused across plates")

    def test_png_dimensions_match_plate(self):
        self.plate["backingPixels"] = "704x326"
        self.reject("PNG dimensions")

    def test_non_retina_backing_is_not_hardcoded(self):
        self.plate["backingPixels"] = "704x326"
        for name in self.plate["files"]:
            if "-half-" not in name:
                self.png(name, (704, 326))
        self.save()
        validator.validate_manifest(self.root)

    def test_truncated_png(self):
        (self.root / self.plate["files"][0]).write_bytes(b"\x89PNG\r\n\x1a\n")
        self.reject("PNG")

    def test_missing_png(self):
        (self.root / self.plate["files"][0]).unlink()
        self.reject("missing or empty")

    def test_unsafe_path(self):
        self.run_record["replayFile"] = "../outside.json"
        self.reject("unsafe")

    def test_symlink_image(self):
        path = self.root / self.plate["files"][0]
        path.rename(self.root / "target.png")
        path.symlink_to(self.root / "target.png")
        self.reject("symlink")

    def test_symlink_manifest(self):
        target = self.root / "target.json"
        self.manifest_path.rename(target)
        self.manifest_path.symlink_to(target)
        with self.assertRaisesRegex(validator.ValidationError, "symlink"):
            validator.validate_manifest(self.root)

    def test_missing_manifest(self):
        self.manifest_path.unlink()
        with self.assertRaisesRegex(validator.ValidationError, "legal-route-manifest"):
            validator.validate_manifest(self.root)

    def test_duplicate_json_key(self):
        self.manifest_path.write_text('{"runs": [], "runs": []}')
        with self.assertRaisesRegex(validator.ValidationError, "duplicate JSON"):
            validator.validate_manifest(self.root)

    def test_wrong_spec_pin(self):
        self.manifest["specificationCommit"] = "0" * 40
        self.reject("specification pin")

    def test_false_missing_census(self):
        self.manifest["missingMilestones"] = []
        self.reject("global missingMilestones")


if __name__ == "__main__":
    unittest.main()
