#!/usr/bin/env python3
"""Fail-closed publication tests. Requires the pinned review dependencies."""
import hashlib
from html.parser import HTMLParser
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image
import package_legal_route as packager
import test_validate_legal_route as fixtures
from validate_legal_route import ValidationError, validate_manifest


class Links(HTMLParser):
    def __init__(self):
        super().__init__()
        self.targets = []

    def handle_starttag(self, tag, attrs):
        self.targets.extend(value for key, value in attrs if key in {'href', 'src'})


class PackageLegalRouteTests(unittest.TestCase):
    def setUp(self):
        self.fixture = fixtures.LegalRouteTests('setUp')
        self.fixture.setUp()
        self.addCleanup(self.fixture.doCleanups)
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.parent = Path(temporary.name)
        self.dest = self.parent / 'output'
        self.root = self.fixture.root
        self.labels = dict(source_commit='a' * 40, run_id='12345', configuration='Release')
        for run in self.fixture.manifest['runs']:
            for plate in run['plates']:
                for name in plate['files']:
                    size = (352, 163) if '-half-' in name else (1408, 652)
                    image = Image.new('RGB', size, 'black')
                    image.putpixel((0, 0), (255, 255, 255))
                    image.save(self.root / name)

    def package(self, **overrides):
        return packager.package_packet(self.root, self.dest, **(self.labels | overrides))

    def assert_unpublished(self):
        self.assertFalse(self.dest.exists())
        self.assertEqual(list(self.parent.glob('.legal-route-staging-*')), [])

    def test_valid_files_hashes_links_and_labels(self):
        before = validate_manifest(self.root)
        result = self.package()
        self.assertEqual(result['result'], 'PNG_FILES_DECODED_NOT_ACCEPTANCE')
        self.assertEqual(result['decodedImages'], len(before['imageSHA256']))
        self.assertEqual(result['sourceCommit'], self.labels['source_commit'])
        self.assertEqual(result['hostedRun'], self.labels['run_id'])
        self.assertEqual(result['configuration'], 'Release')
        self.assertIn('Caller-supplied', result['provenance'])
        self.assertIn('visual acceptance', result['limits'])
        self.assertIn('No simulation replay', result['limits'])
        self.assertEqual(result['missingMilestones'], before['missingMilestones'])
        self.assertTrue(result['missingMilestones'])
        self.assertEqual(json.loads((self.dest / 'validation.json').read_text()), result)
        for name in ['legal-route-manifest.json', *before['imageSHA256'], *before['replaySHA256']]:
            self.assertEqual((self.root / name).read_bytes(), (self.dest / name).read_bytes())
        for name, expected in (before['imageSHA256'] | before['replaySHA256']).items():
            self.assertEqual(hashlib.sha256((self.dest / name).read_bytes()).hexdigest(), expected)
        links = Links()
        links.feed((self.dest / 'index.html').read_text())
        self.assertGreater(len(links.targets), len(before['imageSHA256']))
        for target in links.targets:
            self.assertFalse(':' in target or target.startswith('/'))
            self.assertTrue((self.dest / target).is_file(), target)

    def test_corrupt_body_with_valid_header(self):
        path = self.root / self.fixture.plate['files'][0]
        path.write_bytes(path.read_bytes()[:33] + b'corrupt PNG body')
        validate_manifest(self.root)  # Header-only validation must not be the failing layer.
        with self.assertRaises(ValidationError):
            self.package()
        self.assert_unpublished()

    def test_blank_image(self):
        Image.new('RGB', (1408, 652), 'black').save(self.root / self.fixture.plate['files'][0])
        validate_manifest(self.root)
        with self.assertRaisesRegex(ValidationError, 'blank PNG'):
            self.package()
        self.assert_unpublished()

    def test_existing_destination_untouched(self):
        self.dest.mkdir()
        marker = self.dest / 'marker'
        marker.write_bytes(b'preserve')
        with self.assertRaisesRegex(ValidationError, 'refusing overwrite'):
            self.package()
        self.assertEqual(list(self.dest.iterdir()), [marker])
        self.assertEqual(marker.read_bytes(), b'preserve')

    def test_dangling_destination_symlink_untouched(self):
        self.dest.symlink_to(self.parent / 'missing')
        with self.assertRaisesRegex(ValidationError, 'refusing overwrite'):
            self.package()
        self.assertTrue(self.dest.is_symlink())

    def test_invalid_labels(self):
        for field, values in {'source_commit': ['abc', 'A' * 40, 'g' * 40, None],
                              'run_id': ['0', '-1', 'abc', '01', 123],
                              'configuration': ['debug', 'Staging', None]}.items():
            for value in values:
                with self.subTest(field=field, value=value):
                    with self.assertRaises(ValidationError):
                        self.package(**{field: value})
                    self.assert_unpublished()

    def test_missing_pillow(self):
        with patch.object(packager, 'Image', None):
            with self.assertRaisesRegex(ValidationError, 'Pillow is required'):
                self.package()
        self.assert_unpublished()

    def test_complete_census_required(self):
        with self.assertRaisesRegex(ValidationError, 'missing milestones'):
            self.package(require_complete=True)
        self.assert_unpublished()

    def test_mid_copy_failure_cleanup(self):
        original_copy = shutil.copyfile
        calls = []
        def failing_copy(source, target):
            calls.append(source)
            if len(calls) == 3:
                raise OSError('injected mid-copy failure')
            return original_copy(source, target)
        with patch.object(packager.shutil, 'copyfile', side_effect=failing_copy):
            with self.assertRaisesRegex(ValidationError, 'injected mid-copy failure'):
                self.package()
        self.assertEqual(len(calls), 3)
        self.assert_unpublished()

    def test_copy_mutation_detected(self):
        original_copy = shutil.copyfile
        def changing_copy(source, target):
            result = original_copy(source, target)
            if str(source).endswith('.png'):
                with Image.open(target) as image:
                    size = image.size
                Image.new('RGB', size, 'red').save(target)
            return result
        with patch.object(packager.shutil, 'copyfile', side_effect=changing_copy):
            with self.assertRaisesRegex(ValidationError, 'changed during copy'):
                self.package()
        self.assert_unpublished()

    def test_cli_nonexistent_packet(self):
        result = subprocess.run([sys.executable, str(Path(packager.__file__)),
                                 str(self.parent / 'nonexistent'), str(self.dest),
                                 '--source', self.labels['source_commit'], '--run', '12345',
                                 '--configuration', 'Release'], capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(result.stderr)
        self.assert_unpublished()

    def test_html_escaping(self):
        self.fixture.plate['visibilityQualification'] = '<script>alert("xss")</script>'
        self.fixture.save()
        self.package()
        html = (self.dest / 'index.html').read_text()
        self.assertIn('&lt;script&gt;', html)
        self.assertNotIn('<script>', html)


if __name__ == '__main__':
    unittest.main()
