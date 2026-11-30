#!/usr/bin/env python3
"""Synthetic fail-closed V1 packet tooling tests, not native visual acceptance."""
import copy
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image
import package_v1_hud_comparison as tool
import test_validate_legal_route as fixtures
from test_package_legal_route import Links
from validate_legal_route import ValidationError, MILESTONES, sha256


def box(x, y, width=20, height=20):
    return dict(x=x, y=y, width=width, height=height)


def measured(plate, overlapping=False):
    badge = box(100, 100, 64, 64) if overlapping else box(300, 10, 64, 64)
    frames = {'upgrade-badge': badge, 'upgrade-badge-glyph': box(badge['x'] + 20, badge['y'] + 20, 12, 12),
              'control-stick-base': box(10, 230, 80, 80), 'control-dodge': box(600, 230, 80, 80),
              'control-pause': box(650, 10, 40, 40), 'caption-0': box(400, 150, 120, 10)}
    checks = []
    controls = ('control-stick-base', 'control-dodge', 'control-pause')
    for first, others in [('upgrade-badge', controls),
                          ('caption-0', (*controls, 'upgrade-badge', 'upgrade-badge-glyph'))]:
        for second in others:
            checks.append(dict(first=first, second=second,
                               overlapAreaPointsSquared=tool.overlap(frames[first], frames[second])))
    attacks = []
    if plate['milestone'] == 'boss-combat':
        for name in ('boss-attack', 'telegraph-ring-boss-attack'):
            bounds = box(100, 100, 80, 80)
            attacks.append(dict(name=name, projectedFrame=bounds,
                                badgeOverlapAreaPointsSquared=tool.overlap(badge, bounds),
                                glyphOverlapAreaPointsSquared=tool.overlap(frames['upgrade-badge-glyph'], bounds)))
    return dict(schemaVersion='native-hud-visibility-001', tick=plate['tick'], digest=plate['digest'],
                coordinateSpace='704x326 logical viewport points, top-left origin',
                hudProjectedFrames=frames, separationChecks=checks, bossAttackGeometry=attacks,
                visibleCaptionCount=1, captionReadiness='LIVE_RENDERED_CAPTIONS_MEASURED',
                qualification='MEASURED_GEOMETRY_ONLY_OWNER_AND_HUMAN_REVIEW_REQUIRED')


class V1ComparisonTests(unittest.TestCase):
    def setUp(self):
        fixture = fixtures.LegalRouteTests('setUp')
        fixture.setUp()
        self.addCleanup(fixture.doCleanups)
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.parent = Path(self.temp.name)
        self.before = self.parent / 'before'
        self.after = self.parent / 'after'
        self.dest = self.parent / 'output'
        manifest = fixture.manifest
        run = next(row for row in manifest['runs'] if row['profile'] == 'competent')
        run['tick'] = 12800
        run['plates'][0]['tick'] = 12800
        replay_path = fixture.root / run['replayFile']
        replay = json.loads(replay_path.read_text())
        replay['commands'] = [dict(tick=tick, moveX=0, moveY=0, dodgePressed=False) for tick in range(1, 12801)]
        fixture.write_json(replay_path, replay)
        for milestone, tick in [('boss-combat', 12795), ('dense-encounter', 3500)]:
            plate = copy.deepcopy(run['plates'][0])
            plate.update(milestone=milestone, tick=tick, outcome='playing', objectiveNode='court',
                         prefix=f'route-competent-{milestone}', bossID='42', telegraphOwnerIDs=['42'])
            plate['files'] = [f'{plate["prefix"]}-{variant}.png' for variant in sorted(fixtures.validator.VARIANTS)]
            run['plates'].append(plate)
            for name in plate['files']:
                fixture.png(name, (352, 163) if '-half-' in name else (1408, 652))
        run['missingMilestones'] = sorted(MILESTONES - {'success', 'boss-combat', 'dense-encounter'})
        manifest['missingMilestones'] = run['missingMilestones'][:]
        fixture.save()
        shutil.copytree(fixture.root, self.before)
        shutil.copytree(fixture.root, self.after)
        for root in (self.before, self.after):
            for path in root.glob('*.png'):
                size = (352, 163) if '-half-' in path.name else ((1408, 652) if root == self.before else (704, 326))
                image = Image.new('RGB', size, 'black')
                image.putpixel((0, 0), (255, 255, 255))
                image.save(path)
            current = self.load(root)
            for record in current['runs']:
                for plate in record['plates']:
                    plate['backingPixels'] = '1408x652' if root == self.before else '704x326'
                    if record['profile'] == 'competent' and plate['milestone'] in tool.MILESTONES and root == self.after:
                        plate['nativeHUDVisibility'] = measured(plate)
                        plate['renderCamera'] = dict(x=12, y=20, xScale=1, yScale=1, rotationRadians=0)
                        plate['renderCrop'] = box(-340, -143, 704, 326)
                        plate['selectedUpgrade'] = 'ricochetPulse'
            self.save(root, current)
        self.labels = dict(before_source='a' * 40, after_source='b' * 40)

    def load(self, root):
        return json.loads((root / tool.MANIFEST).read_text())

    def save(self, root, manifest):
        (root / tool.MANIFEST).write_text(json.dumps(manifest))

    def mutate(self, root, change, milestone='boss-combat'):
        manifest = self.load(root)
        run = next(row for row in manifest['runs'] if row['profile'] == 'competent')
        plate = next(row for row in run['plates'] if row['milestone'] == milestone)
        change(plate)
        self.save(root, manifest)

    def package(self, **overrides):
        return tool.package_comparison(self.before, self.after, self.dest, **(self.labels | overrides))

    def reject(self, message):
        with self.assertRaisesRegex(ValidationError, message):
            self.package()
        self.assertFalse(self.dest.exists())
        self.assertEqual(list(self.parent.glob('.v1-hud-staging-*')), [])

    def test_byte_preservation_hashes_density_and_resolvable_links(self):
        result = self.package()
        self.assertEqual(result['status'], 'STATIC_COMPARISON_NOT_ACCEPTANCE')
        self.assertEqual(json.loads((self.dest / 'comparison.json').read_text()), result)
        for side, root in [('before', self.before), ('after', self.after)]:
            for name, expected in result[side]['fileSHA256'].items():
                self.assertEqual((root / name).read_bytes(), (self.dest / side / name).read_bytes())
                self.assertEqual(sha256(self.dest / side / name), expected)
        index = (self.dest / 'index.html').read_text()
        self.assertIn('1408x652', index)
        self.assertIn('704x326', index)
        self.assertIn('equal 704-point logical width', index)
        self.assertIn('36/100 BLOCK', index)
        self.assertIn('NOT_RECORDED_CANNOT_ASSERT_CAMERA_IDENTITY', json.dumps(result))
        self.assertIn('NOT_RECORDED_IN_ORIGINAL_CAPTURE', index)
        links = Links()
        links.feed(index)
        for name in links.targets:
            self.assertTrue((self.dest / name).is_file(), name)

    def test_instrumented_before_nonzero_overlap_is_preserved(self):
        self.mutate(self.before, lambda p: p.update(nativeHUDVisibility=measured(p, overlapping=True)))
        result = self.package()
        rows = result['before']['plates']['boss-combat']['visibility']['native']['bossAttackGeometry']
        self.assertGreater(rows[0]['badgeOverlapAreaPointsSquared'], 0)
        self.assertGreater(rows[0]['glyphOverlapAreaPointsSquared'], 0)

    def test_same_recorded_camera_compares_and_mismatch_rejects(self):
        for milestone in tool.MILESTONES:
            self.mutate(self.before, lambda p: p.update(renderCamera=dict(x=12, y=20, xScale=1, yScale=1, rotationRadians=0),
                                                       renderCrop=box(-340, -143, 704, 326)), milestone)
        result = self.package()
        self.assertEqual(result['identityChecks']['boss-combat']['camera'], 'RECORDED_EQUAL')
        self.dest = self.parent / 'second-output'
        self.mutate(self.after, lambda p: p['renderCamera'].update(x=13))
        self.reject('camera geometry mismatch')

    def test_missing_after_measurements_reject(self):
        self.mutate(self.after, lambda p: p.pop('nativeHUDVisibility'))
        self.reject('after nativeHUDVisibility is required')

    def test_after_nonzero_attack_overlap_reject(self):
        self.mutate(self.after, lambda p: p.update(nativeHUDVisibility=measured(p, overlapping=True)))
        self.reject('after badge/glyph overlaps')

    def test_forged_zero_overlap_reject(self):
        def change(p):
            p['nativeHUDVisibility'] = measured(p, overlapping=True)
            for row in p['nativeHUDVisibility']['bossAttackGeometry']:
                row['badgeOverlapAreaPointsSquared'] = 0
        self.mutate(self.after, change)
        self.reject('reported attack overlap differs')

    def test_missing_ring_reject(self):
        self.mutate(self.after, lambda p: p['nativeHUDVisibility']['bossAttackGeometry'].pop())
        self.reject('ring geometry required')

    def test_missing_separation_check_reject(self):
        self.mutate(self.after, lambda p: p['nativeHUDVisibility']['separationChecks'].pop())
        self.reject('missing badge/caption separation checks')

    def test_caption_count_mismatch_reject(self):
        self.mutate(self.after, lambda p: p['nativeHUDVisibility'].update(visibleCaptionCount=0))
        self.reject('caption count mismatch')

    def test_after_caption_clipped_at_each_viewport_edge_reject(self):
        for x, y in [(-1, 150), (585, 150), (400, -1), (400, 317)]:
            with self.subTest(x=x, y=y):
                def change(p):
                    evidence = measured(p)
                    evidence['hudProjectedFrames']['caption-0'].update(x=x, y=y)
                    for row in evidence['separationChecks']:
                        row['overlapAreaPointsSquared'] = tool.overlap(
                            evidence['hudProjectedFrames'][row['first']],
                            evidence['hudProjectedFrames'][row['second']])
                    p['nativeHUDVisibility'] = evidence
                self.mutate(self.after, change)
                self.reject('after caption outside viewport: caption-0')

    def test_nonfinite_bounds_reject(self):
        self.mutate(self.after, lambda p: p['nativeHUDVisibility']['hudProjectedFrames']['upgrade-badge'].update(x=float('nan')))
        self.reject('nonfinite JSON constant')

    def test_dense_tick_mismatch_reject(self):
        self.mutate(self.before, lambda p: p.update(tick=3501), 'dense-encounter')
        self.reject('dense-encounter tick mismatch')

    def test_boss_favorable_frame_reject(self):
        self.mutate(self.before, lambda p: p.update(tick=12800))
        self.reject('retain original tick12795')

    def test_digest_mismatch_reject(self):
        self.mutate(self.before, lambda p: p.update(digest='c' * 64))
        self.reject('boss-combat digest mismatch')

    def test_replay_mismatch_reject(self):
        path = self.before / 'route-competent-replay.json'
        replay = json.loads(path.read_text())
        replay['commands'][0]['moveX'] = 1
        path.write_text(json.dumps(replay))
        self.reject('replaySHA256 mismatch')

    def test_selected_upgrade_mismatch_reject(self):
        self.mutate(self.after, lambda p: p.update(selectedUpgrade='ghostStep'))
        self.reject('selectedUpgrade differs')

    def test_source_labels_reject(self):
        for value in ('short', 'A' * 40, None, '<script>'):
            with self.subTest(value=value), self.assertRaises(ValidationError):
                self.package(before_source=value)
        self.assertFalse(self.dest.exists())

    def test_corrupt_body_reject(self):
        path = self.after / 'route-competent-boss-combat-native-704x326.png'
        path.write_bytes(path.read_bytes()[:33] + b'corrupt PNG body')
        self.reject('comparison could not be packaged')

    def test_blank_image_reject(self):
        Image.new('RGB', (704, 326), 'black').save(self.after / 'route-competent-boss-combat-native-704x326.png')
        self.reject('blank PNG')

    def test_symlink_input_reject(self):
        path = self.before / 'route-competent-boss-combat-native-704x326.png'
        target = self.parent / 'external.png'
        path.rename(target)
        path.symlink_to(target)
        self.reject('symlink rejected')

    def test_missing_file_reject(self):
        (self.after / 'route-competent-boss-combat-native-704x326.png').unlink()
        self.reject('missing or empty file')

    def test_existing_destination_is_untouched(self):
        self.dest.mkdir()
        marker = self.dest / 'marker'
        marker.write_text('preserve')
        with self.assertRaisesRegex(ValidationError, 'refusing overwrite'):
            self.package()
        self.assertEqual(list(self.dest.iterdir()), [marker])
        self.assertEqual(marker.read_text(), 'preserve')

    def test_dangling_destination_symlink_is_untouched(self):
        self.dest.symlink_to(self.parent / 'missing')
        with self.assertRaisesRegex(ValidationError, 'refusing overwrite'):
            self.package()
        self.assertTrue(self.dest.is_symlink())

    def test_camera_nonfinite_reject(self):
        self.mutate(self.after, lambda p: p['renderCamera'].update(x=1e309))
        self.reject('nonfinite JSON constant')

    def test_after_glyph_outside_badge_reject(self):
        self.mutate(self.after, lambda p: p['nativeHUDVisibility']['hudProjectedFrames']['upgrade-badge-glyph'].update(x=600))
        self.reject('after glyph outside badge')

    def test_no_live_captions_does_not_claim_coverage(self):
        def clear(p):
            evidence = p['nativeHUDVisibility']
            evidence['hudProjectedFrames'].pop('caption-0')
            evidence['separationChecks'] = [row for row in evidence['separationChecks'] if row['first'] != 'caption-0']
            evidence['visibleCaptionCount'] = 0
            evidence['captionReadiness'] = 'NO_LIVE_CAPTIONS_IN_THIS_CAPTURE; matrix coverage remains separate'
        self.mutate(self.after, clear)
        result = self.package()
        self.assertEqual(result['after']['plates']['boss-combat']['visibility']['native']['visibleCaptionCount'], 0)
        self.assertIn('NO_LIVE_CAPTIONS_IN_THIS_CAPTURE', (self.dest / 'index.html').read_text())

    def test_copy_mutation_reject_and_cleanup(self):
        original = shutil.copyfile
        def mutation(source, target):
            result = original(source, target)
            if str(source).endswith('.png'):
                Path(target).write_bytes(b'changed')
            return result
        with patch.object(tool.shutil, 'copyfile', side_effect=mutation):
            self.reject('input changed during copy')

    def test_html_escaping(self):
        self.mutate(self.after, lambda p: p['nativeHUDVisibility'].update(captionReadiness='<script>bad</script>'))
        self.package()
        index = (self.dest / 'index.html').read_text()
        self.assertNotIn('<script>', index)
        self.assertIn('&lt;script&gt;', index)

    def test_missing_pillow_reject(self):
        with patch.object(tool, 'Image', None):
            self.reject('Pillow is required')

    def test_cli_reports_failure_without_output(self):
        process = subprocess.run([sys.executable, str(Path(tool.__file__)), str(self.parent / 'missing'),
                                  str(self.after), str(self.dest), '--before-source', 'a' * 40,
                                  '--after-source', 'b' * 40], capture_output=True, text=True)
        self.assertEqual(process.returncode, 1)
        self.assertIn('INVALID', process.stderr)
        self.assertFalse(self.dest.exists())

    def test_cli_success_creates_index_and_metric_manifest(self):
        process = subprocess.run([sys.executable, str(Path(tool.__file__)), str(self.before),
                                  str(self.after), str(self.dest), '--before-source', 'a' * 40,
                                  '--after-source', 'b' * 40], capture_output=True, text=True)
        self.assertEqual(process.returncode, 0, process.stderr)
        self.assertEqual(json.loads(process.stdout)['status'], 'STATIC_COMPARISON_NOT_ACCEPTANCE')
        self.assertTrue((self.dest / 'index.html').is_file())
        self.assertTrue((self.dest / 'comparison.json').is_file())


if __name__ == '__main__':
    unittest.main()
