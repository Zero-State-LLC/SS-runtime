#!/usr/bin/env python3
"""Adversarial validator tests using SYNTHETIC images, not native capture evidence.

These tiny stdlib-generated PNGs certify validator behavior only. They must never
be copied into a GameScene artifact or presented as renderer/device acceptance.
"""

import copy
import os
import json
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import patch
import zlib

import validate_prop_motion as validator


def setUpModule():
    if os.environ.get("SS_REQUIRE_PILLOW") == "1" and validator.Image is None:
        raise RuntimeError(
            "SS_REQUIRE_PILLOW=1 but Pillow is not importable; 6 image tests would skip silently"
        )


def synthetic_png(path, size=(704, 326), color=(80, 80, 80)):
    """Write a deliberately synthetic RGB PNG without depending on Pillow."""
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    width, height = size
    rows = (b"\0" + bytes(color) * width) * height
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


class SyntheticEvidenceTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="SYNTHETIC-prop-validator-")
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        self.resources = self.base / "resources"
        (self.resources / "contracts").mkdir(parents=True)
        (self.resources / "RuntimeAssets").mkdir()
        self.frames = ["SYNTHETIC-player-1.png", "SYNTHETIC-player-2.png"]
        for frame in self.frames:
            synthetic_png(self.resources / "RuntimeAssets" / frame)
        catalog = {"entries": [{"record": {"assetId": f"actor_player_SYNTHETIC_{i}", "runtimePath": frame}}
                               for i, frame in enumerate(self.frames)]}
        (self.resources / "contracts/asset-catalog-001.json").write_text(json.dumps(catalog))
        for label, color in (("control", (80, 80, 80)), ("changed", (110, 110, 110))):
            for kind in ("native", "half", "grayscale"):
                synthetic_png(self.base / f"SYNTHETIC-{label}-{kind}.png", (352, 163) if kind == "half" else (704, 326), color)
        self.manifest = {"schemaVersion": validator.SCHEMA, "status": "COMPARISON_ONLY_NOT_ADOPTED",
                         "configuration": "Debug", "specificationCommit": "SYNTHETIC-TEST-NOT-NATIVE", "runs": []}
        phases = ["retreat", "retreat", "front-hold", "front-hold", "advance", "advance",
                  "rear-hold", "rear-hold", "exit", "exit", "done"]
        xs = [0, 3, 3, 3, 1, 0, 0, 0, 3, 4, 4]
        self.parklet = "environment-upright-env_prop_parklet-SYNTHETIC"
        for speed in (1.0, 0.5):
            for reduced in (False, True):
                run_id = f"SYNTHETIC-{speed}-{reduced}"
                run = {"id": run_id, "speed": speed, "reducedMotion": reduced,
                       "startTick": 1500, "startDigest": validator.START_DIGEST, "endTick": 1510,
                       "endDigest": "a" * 64, "replayDigest": "a" * 64, "completed": True,
                       "replayFile": run_id + ".json", "records": []}
                for index, (phase, x) in enumerate(zip(phases, xs)):
                    selected = x < 2
                    prop = {"name": self.parklet, "sceneCanvas": {"x": 0, "y": 0, "width": 2, "height": 2},
                            "effectiveDepth": 2, "originalAlpha": 1, "candidateAlpha": 0.35 if selected else 1,
                            "restoredAlpha": 1}
                    record = {"index": index, "displayTime": index / (60 * speed), "tick": 1500 + index,
                              "phase": phase, "playerWorld": [x, 0],
                              "playerSceneCanvas": {"x": x, "y": 0, "width": 1, "height": 1},
                              "playerEffectiveDepth": 1, "framePath": self.frames[index % 2],
                              "clip": "player_move|s",
                              "selected": [self.parklet] if selected else [], "props": [prop],
                              "displayFile": f"SYNTHETIC-{'changed' if selected else 'control'}-half.png",
                              "captureDigestBefore": "b" * 64, "captureDigestAfter": "b" * 64,
                              "capture": {}}
                    for treatment in ("control", "candidate", "restored"):
                        label = "changed" if selected and treatment == "candidate" else "control"
                        record["capture"][treatment] = {kind: f"SYNTHETIC-{label}-{kind}.png"
                                                        for kind in ("native", "half", "grayscale")}
                    run["records"].append(record)
                axis = round(speed * 32767)
                replay = dict(validator.VERSIONS, seed=1, ticks=1510, digest="a" * 64,
                              commands=[{"t": t, "x": x, "y": 0, "d": False}
                                        for t, x in ((1, 1), (1501, axis), (1504, -axis), (1508, axis))])
                (self.base / run["replayFile"]).write_text(json.dumps(replay))
                self.manifest["runs"].append(run)
        self.path = self.base / "manifest.json"

    @property
    def current_run(self):
        return self.manifest["runs"][0]

    @property
    def record(self):
        return self.current_run["records"][0]

    def validate(self, metadata_only=True):
        self.path.write_text(json.dumps(self.manifest))
        return validator.validate_manifest(self.path, resources=self.resources, metadata_only=metadata_only)

    def reject(self, message=None, metadata_only=True):
        with self.assertRaisesRegex(validator.ValidationError, message or ".+"):
            self.validate(metadata_only)

    def test_synthetic_metadata_is_explicitly_partial(self):
        report = self.validate()
        self.assertEqual(report["result"], "PARTIAL_METADATA_ONLY")
        self.assertFalse(report["imagesValidated"])
        self.assertIn("app-side evidence", report["replay"])
        self.assertIn("multi-occluder", report["limits"])

    @unittest.skipIf(validator.Image is None, "Pillow unavailable: full synthetic image checks cannot run")
    def test_synthetic_full_validation(self):
        self.assertTrue(self.validate(False)["imagesValidated"])

    def test_no_pillow_fails_closed_unless_partial_explicit(self):
        with patch.object(validator, "Image", None):
            self.reject("Pillow", metadata_only=False)
            self.assertFalse(self.validate()["imagesValidated"])

    def test_identity_and_unknown_claims(self):
        baseline = copy.deepcopy(self.manifest)
        for key, value in (("schemaVersion", "future"), ("status", "ADOPTED"),
                           ("configuration", "Release"), ("specificationCommit", ""), ("multiOccluder", True)):
            with self.subTest(key=key):
                self.manifest = copy.deepcopy(baseline)
                self.manifest[key] = value
                self.reject()

    def test_modes_missing_duplicate_or_wrong_type(self):
        baseline = copy.deepcopy(self.manifest)
        for key, value in (("speed", True), ("speed", 2), ("reducedMotion", 0), ("completed", 1)):
            with self.subTest(key=key, value=value):
                self.manifest = copy.deepcopy(baseline)
                self.current_run[key] = value
                self.reject()
        self.manifest = copy.deepcopy(baseline)
        self.manifest["runs"][1] = copy.deepcopy(self.current_run)
        self.reject("duplicate")
        self.manifest["runs"].pop()
        self.reject("four")

    def test_missing_fields(self):
        baseline = copy.deepcopy(self.manifest)
        for owner, key in (("manifest", "runs"), ("run", "speed"), ("record", "framePath"),
                           ("record", "captureDigestBefore"), ("record", "displayFile")):
            with self.subTest(owner=owner, key=key):
                self.manifest = copy.deepcopy(baseline)
                target = self.manifest if owner == "manifest" else self.current_run if owner == "run" else self.record
                del target[key]
                self.reject()

    def test_independent_classifier(self):
        baseline = copy.deepcopy(self.manifest)
        for mutate in (lambda: self.record.update(selected=[]),
                       lambda: self.record["props"][0].update(effectiveDepth=1),
                       lambda: self.record["props"][0]["sceneCanvas"].update(x=1),
                       lambda: self.record["props"][0].update(candidateAlpha=1),
                       lambda: self.record["props"][0].update(restoredAlpha=0.35),
                       lambda: self.record["props"].append(copy.deepcopy(self.record["props"][0]))):
            self.manifest = copy.deepcopy(baseline)
            mutate()
            self.reject()

    def test_nonfinite_and_boolean_geometry(self):
        for value in (float("nan"), float("inf"), True, "1"):
            self.record["playerEffectiveDepth"] = value
            self.reject()

    def test_record_order_and_endpoints(self):
        baseline = copy.deepcopy(self.manifest)
        for key, value in (("index", 9), ("displayTime", -1), ("tick", 1499), ("phase", "mystery")):
            self.manifest = copy.deepcopy(baseline)
            self.record[key] = value
            self.reject()
        self.manifest = copy.deepcopy(baseline)
        self.current_run["records"][3]["displayTime"] = 0
        self.reject("nonmonotonic")

    def test_holds_need_elapsed_stationary_evidence(self):
        self.current_run["records"][3]["playerWorld"] = [3.01, 0]
        self.reject("stationary")

    def test_frozen_trajectory_and_animation(self):
        baseline = copy.deepcopy(self.manifest)
        for record in self.current_run["records"]:
            record["playerWorld"] = [0, 0]
        self.reject("movement/reversal")
        self.manifest = baseline
        for record in self.current_run["records"]:
            record["framePath"] = self.frames[0]
        self.reject("distinct moving")

    def test_known_reduced_motion_and_missing_frames(self):
        self.manifest["runs"][1]["records"][0]["framePath"] = "RuntimeAssets/invented.png"
        self.reject("unknown player")
        self.manifest["runs"][1]["records"][0]["framePath"] = self.frames[0]
        (self.resources / "RuntimeAssets" / self.frames[0]).unlink()
        self.reject("missing file")

    def test_required_phase_captures(self):
        for record in self.current_run["records"]:
            if record["phase"] == "advance":
                for key in ("capture", "captureDigestBefore", "captureDigestAfter"):
                    del record[key]
        self.reject("each phase")

    def test_capture_digest_and_restoration(self):
        self.record["captureDigestAfter"] = "c" * 64
        self.reject("authoritative digest")
        self.record["captureDigestAfter"] = "b" * 64
        self.record["capture"]["restored"]["native"] = "SYNTHETIC-changed-native.png"
        self.reject("restored bytes")

    def test_clear_capture_must_match_bytes(self):
        self.current_run["records"][1]["capture"]["candidate"]["native"] = "SYNTHETIC-changed-native.png"
        self.reject("clear capture")

    def test_traversal_absolute_backslash_and_symlink(self):
        baseline = self.record["capture"]["control"]["native"]
        for value in ("../outside.png", "/etc/passwd", "..\\outside.png", "C:/outside.png"):
            self.record["capture"]["control"]["native"] = value
            self.reject("unsafe")
        self.record["capture"]["control"]["native"] = "escape.png"
        (self.base / "escape.png").symlink_to("/etc/passwd")
        self.reject("escapes")
        self.record["capture"]["control"]["native"] = baseline
        self.current_run["replayFile"] = "../replay.json"
        self.reject("unsafe")

    def test_replay_binding_versions_and_commands(self):
        path = self.base / self.current_run["replayFile"]
        baseline = json.loads(path.read_text())
        mutations = [lambda r: r.update(ticks=1511), lambda r: r.update(digest="c" * 64),
                     lambda r: r.update(rulesetVersion="future"), lambda r: r.update(seed=True),
                     lambda r: r["commands"][1].update(t=1), lambda r: r["commands"][1].update(x=32768),
                     lambda r: r["commands"][1].update(d=0), lambda r: r["commands"][1].update(u=256),
                     lambda r: r.update(commands=r["commands"][:2])]
        for mutate in mutations:
            replay = copy.deepcopy(baseline)
            mutate(replay)
            path.write_text(json.dumps(replay))
            self.reject()

    def test_speed_label_must_match_actual_input(self):
        self.current_run["speed"] = 0.5
        self.reject("command magnitude")

    def test_non_locomotion_frames_do_not_prove_movement_playback(self):
        for record in self.current_run["records"]:
            record["clip"] = "player_hit|s"
        self.reject("moving frame paths")

    def test_missing_clip_fails_closed(self):
        del self.record["clip"]
        self.reject("missing=.*clip")

    def test_continuation_cannot_dodge_or_choose_upgrade(self):
        path = self.base / self.current_run["replayFile"]
        baseline = json.loads(path.read_text())
        for changes in ({"d": True}, {"u": 0}, {"y": 100}):
            replay = copy.deepcopy(baseline)
            replay["commands"][1].update(changes)
            path.write_text(json.dumps(replay))
            self.reject("straight-axis")

    def test_duplicate_json_keys(self):
        self.path.write_text('{"runs": [], "runs": []}')
        with self.assertRaisesRegex(validator.ValidationError, "duplicate JSON key"):
            validator.load_json(self.path)

    def test_parklet_transitions_cannot_be_replaced_by_other_props(self):
        for record in self.current_run["records"]:
            record["props"][0]["name"] = "environment-upright-other-prop"
            if record["selected"]:
                record["selected"] = ["environment-upright-other-prop"]
        self.reject("parklet needs captured")

    def test_missing_phase_and_regressed_phase(self):
        baseline = copy.deepcopy(self.manifest)
        self.current_run["records"][-1]["phase"] = "exit"
        self.reject("missing phase")
        self.manifest = baseline
        self.current_run["records"][-1]["phase"] = "retreat"
        self.reject("phase order")

    def test_optional_live_writer_fields(self):
        self.manifest["scope"] = "SYNTHETIC fixture only"
        self.manifest["untested"] = ["multiple overlapping occluders"]
        self.record.update(clip="player_move_s", camera=[1, 2], displayFile="SYNTHETIC-changed-half.png")
        self.validate()
        self.record["camera"] = [1]
        self.reject("camera must")
        self.record["camera"] = [1, 2]
        self.record["displayFile"] = "../outside.png"
        self.reject("unsafe")

    @unittest.skipIf(validator.Image is None, "Pillow unavailable: full synthetic image checks cannot run")
    def test_display_file_dimensions(self):
        self.record["displayFile"] = "SYNTHETIC-changed-half.png"
        self.validate(False)
        self.record["displayFile"] = "SYNTHETIC-changed-native.png"
        self.reject("half-scale", metadata_only=False)

    @unittest.skipIf(validator.Image is None, "Pillow unavailable: full synthetic image checks cannot run")
    def test_truncated_png_is_rejected(self):
        (self.base / "SYNTHETIC-changed-native.png").write_bytes(b"not a PNG")
        self.reject("invalid capture", metadata_only=False)

    def test_each_movement_leg_and_replay_interval_required(self):
        for record in self.current_run["records"]:
            if record["phase"] == "advance":
                record["playerWorld"] = [1, 0]
        self.reject("advance lacks actual movement")

    def test_replay_must_cover_exit_not_just_first_reversal(self):
        path = self.base / self.current_run["replayFile"]
        replay = json.loads(path.read_text())
        replay["commands"] = replay["commands"][:-1]
        path.write_text(json.dumps(replay))
        self.reject("covering exit")

    def test_display_timestamps_strict_ticks_nondecreasing(self):
        self.current_run["records"][1]["displayTime"] = self.record["displayTime"]
        self.reject("nonmonotonic")
        self.current_run["records"][1]["displayTime"] = 0.01
        repeated = copy.deepcopy(self.record)
        repeated["displayTime"] = 0.005
        self.current_run["records"].insert(1, repeated)
        for index, record in enumerate(self.current_run["records"]):
            record["index"] = index
        self.validate()
        repeated["playerWorld"] = [0.1, 0]
        self.reject("without a tick")

    def test_restored_half_and_grayscale_must_match_bytes(self):
        for kind in ("half", "grayscale"):
            with self.subTest(kind=kind):
                baseline = self.record["capture"]["restored"][kind]
                self.record["capture"]["restored"][kind] = f"SYNTHETIC-changed-{kind}.png"
                self.reject(f"{kind} restored bytes")
                self.record["capture"]["restored"][kind] = baseline

    def test_directory_input(self):
        self.validate()
        report = validator.validate_manifest(self.base, resources=self.resources, metadata_only=True)
        self.assertFalse(report["imagesValidated"])

    @unittest.skipIf(validator.Image is None, "Pillow unavailable: full synthetic image checks cannot run")
    def test_retina_native_does_not_change_logical_half_size(self):
        for label, color in (("control", (80, 80, 80)), ("changed", (110, 110, 110))):
            for kind in ("native", "grayscale"):
                synthetic_png(self.base / f"SYNTHETIC-{label}-{kind}.png", (1408, 652), color)
        self.validate(False)
        synthetic_png(self.base / "SYNTHETIC-changed-half.png", (704, 326))
        self.reject("dimensions mismatch|352x163", metadata_only=False)

    def test_bounds(self):
        with patch.object(validator, "MAX_RECORDS", 2):
            self.reject("record count")
        with patch.object(validator, "MAX_CAPTURES", 2):
            self.reject("capture count")

    @unittest.skipIf(validator.Image is None, "Pillow unavailable: full synthetic image checks cannot run")
    def test_selected_transparent_margin_need_not_change_every_image(self):
        self.record["capture"]["candidate"] = copy.deepcopy(self.record["capture"]["control"])
        self.validate(False)
        for record in self.current_run["records"]:
            record["capture"]["candidate"] = copy.deepcopy(record["capture"]["control"])
        self.reject("no changed selected", metadata_only=False)

    @unittest.skipIf(validator.Image is None, "Pillow unavailable: full synthetic image checks cannot run")
    def test_image_dimensions_and_grayscale(self):
        synthetic_png(self.base / "SYNTHETIC-changed-native.png", (10, 10))
        self.reject("dimensions mismatch", metadata_only=False)
        synthetic_png(self.base / "SYNTHETIC-changed-native.png")
        synthetic_png(self.base / "SYNTHETIC-changed-grayscale.png", color=(1, 2, 3))
        self.reject("contains color", metadata_only=False)


if __name__ == "__main__":
    unittest.main()
