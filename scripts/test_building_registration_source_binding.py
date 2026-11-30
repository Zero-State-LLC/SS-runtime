"""Adversarial checks for historical building-landmark source binding."""
import json
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import zlib

import audit_building_registration as audit


class SourceBindingTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.output = self.root / 'report.json'

    def run_audit(self, source=None):
        command = [sys.executable, '-B', str(Path(audit.__file__)),
                   '--output', str(self.output)]
        if source is not None:
            command += ['--source', str(source)]
        return subprocess.run(command, capture_output=True, text=True)

    def test_actual_current_4x_is_rejected_without_output(self):
        source = audit.RUNTIME_ASSETS / 'env_solid_07_service_yard_b@4x.png'
        self.assertTrue(source.is_file(), 'Actual regression asset must be present')
        result = self.run_audit(source)
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn('landmark source mismatch', result.stderr)
        self.assertIn('(688, 656)', result.stderr)
        self.assertFalse(self.output.exists())
        self.assertEqual(result.stdout, '')

    def test_missing_source_preserves_existing_evidence(self):
        self.output.write_bytes(b'historical evidence must not be overwritten')
        result = self.run_audit(self.root / 'missing.png')
        self.assertEqual(result.returncode, 2)
        self.assertIn('landmark source unavailable', result.stderr)
        self.assertEqual(self.output.read_bytes(), b'historical evidence must not be overwritten')

    def test_default_does_not_fall_back_to_4x(self):
        self.assertEqual(audit.SOURCE.name, 'env_solid_07_service_yard_b@1x.png')
        self.assertFalse(audit.SOURCE.exists(), 'Regression checkout has no historical 1x source')
        result = self.run_audit()
        self.assertEqual(result.returncode, 2)
        self.assertIn('landmark source unavailable', result.stderr)
        self.assertFalse(self.output.exists())

    def test_same_dimensions_different_hash_is_rejected(self):
        # Valid synthetic PNG, deliberately NOT art or measurement evidence.
        def chunk(kind, data):
            return struct.pack('>I', len(data)) + kind + data + struct.pack(
                '>I', zlib.crc32(kind + data))
        data = b'\x89PNG\r\n\x1a\n'
        data += chunk(b'IHDR', struct.pack('>IIBBBBB', 256, 192, 8, 0, 0, 0, 0))
        data += chunk(b'IDAT', zlib.compress(bytes(257 * 192)))
        data += chunk(b'IEND', b'')
        source = self.root / 'same-size.png'
        source.write_bytes(data)
        result = self.run_audit(source)
        self.assertEqual(result.returncode, 2)
        self.assertIn('got (256, 192) SHA256', result.stderr)
        self.assertFalse(self.output.exists())

    def test_malformed_png_is_rejected(self):
        source = self.root / 'invalid.png'
        source.write_bytes(b'not an image')
        with self.assertRaisesRegex(ValueError, 'not a PNG'):
            audit.validate_source(source)

    def test_historical_binding_and_unchanged_measurements(self):
        # Do not fake success or silently skip if this history is unavailable.
        result = subprocess.run([
            'git', 'show',
            '56bf0224fabcf69bc16abf73f19312bf7838e81a:'
            'Sources/SurveillanceCore/Resources/RuntimeAssets/'
            'env_solid_07_service_yard_b@1x.png'], cwd=audit.ROOT, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr.decode())
        source = self.root / 'historical.png'
        source.write_bytes(result.stdout)
        result = self.run_audit(source)
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(self.output.read_text())
        retained = json.loads((audit.ROOT / 'docs/review/upright-environment/'
                               'service-building-registration.json').read_text())
        self.assertEqual(report.pop('sourceDimensionsPixels'), [256, 192])
        self.assertEqual(report, retained)
        # Dimensions are independently checked, even if a digest comparison passes.
        with patch.object(audit, 'MEASURED_SOURCE_DIMENSIONS', (688, 656)):
            with self.assertRaisesRegex(ValueError, 'landmark source mismatch'):
                audit.validate_source(source)


if __name__ == '__main__':
    unittest.main()
