#!/usr/bin/env python3
"""Bounded input QA for motion evidence. No native-rendering or adoption claim."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import validate_prop_motion as validator


class MotionInputBoundaryTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.path = self.root / "input.json"

    def test_escaped_null_survives_json_decoding_and_is_rejected_as_path(self):
        # JSON escaping does not remove nulls from the decoded value.
        self.path.write_text(json.dumps({"path": "capture\x00.png"}), encoding="utf-8")
        decoded = validator.load_json(self.path)
        self.assertIn("\x00", decoded["path"])
        with self.assertRaisesRegex(validator.ValidationError, "unsafe relative path"):
            validator.local_file(self.root, decoded["path"])

    def test_invalid_utf8_is_reported_as_validation_error(self):
        self.path.write_bytes(b'{"path":"\xff"}')
        with self.assertRaisesRegex(validator.ValidationError, "invalid JSON"):
            validator.load_json(self.path)

    def test_nonfinite_constants_are_rejected_but_strings_are_preserved(self):
        for value in ("NaN", "Infinity", "-Infinity"):
            with self.subTest(value=value):
                self.path.write_text('{"value":' + value + '}', encoding="utf-8")
                with self.assertRaisesRegex(validator.ValidationError, "nonfinite JSON constant"):
                    validator.load_json(self.path)
                self.path.write_text(json.dumps({"value": value}), encoding="utf-8")
                self.assertEqual(validator.load_json(self.path), {"value": value})

    def test_nested_duplicate_keys_cannot_hide_in_records(self):
        self.path.write_text('{"records":[{"tick":1,"tick":2}]}', encoding="utf-8")
        with self.assertRaisesRegex(validator.ValidationError, "duplicate JSON key: tick"):
            validator.load_json(self.path)

    def test_json_limit_is_inclusive_and_measured_in_bytes(self):
        raw = json.dumps({"value": "é"}, ensure_ascii=False).encode("utf-8")
        self.path.write_bytes(raw)
        with patch.object(validator, "MAX_JSON_BYTES", len(raw)):
            self.assertEqual(validator.load_json(self.path), {"value": "é"})
        with patch.object(validator, "MAX_JSON_BYTES", len(raw) - 1):
            with self.assertRaisesRegex(validator.ValidationError, "JSON exceeds size limit"):
                validator.load_json(self.path)

    def test_resource_limit_accepts_boundary_and_rejects_next_byte(self):
        self.path.write_bytes(b"1234")
        with patch.object(validator, "MAX_JSON_BYTES", 4):
            self.assertEqual(validator.local_file(self.root, self.path.name), self.path.resolve())
            self.path.write_bytes(b"12345")
            with self.assertRaisesRegex(validator.ValidationError, "file exceeds byte limit"):
                validator.local_file(self.root, self.path.name)

    def test_directories_and_dangling_symlinks_are_not_evidence_files(self):
        (self.root / "directory.png").mkdir()
        (self.root / "dangling.png").symlink_to(self.root / "absent.png")
        for name in ("directory.png", "dangling.png"):
            with self.subTest(name=name):
                with self.assertRaisesRegex(validator.ValidationError, "missing file"):
                    validator.local_file(self.root, name)


if __name__ == "__main__":
    unittest.main()
