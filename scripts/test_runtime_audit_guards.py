"""Source-level wiring guards, NOT Swift compilation or native behavior tests."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]

def source(name):
    return (ROOT / name).read_text()

class RuntimeAuditGuards(unittest.TestCase):
    def test_pause_has_one_composed_owner(self):
        scene = source('App/GameScene.swift')
        self.assertNotIn('renderer.root.isPaused = paused', scene)
        self.assertIn('vfx.setRunPaused(paused)', scene)
        vfx = source('App/VFXRenderer.swift')
        self.assertIn('runPaused || frozen', vfx)
        self.assertIn('cameraNode?.position = cameraBase', vfx)

    def test_preferences_cleanup_at_assignment(self):
        vfx = source('App/VFXRenderer.swift')
        self.assertIn('didSet', vfx)
        self.assertIn('settings.reducedMotion && !oldValue.reducedMotion', vfx)
        self.assertIn('settings.reducedFlash && !oldValue.reducedFlash', vfx)
        self.assertIn('clearTransientEffects()', vfx)

    def test_audio_pause_cancels_deferred_work(self):
        audio = source('App/AudioEngine.swift')
        self.assertIn('func setSuspended', audio)
        self.assertIn('soundEngine.setSuspended(paused)', source('App/GameScene.swift'))
        self.assertIn('dropTask?.cancel()', audio)
        self.assertIn('cueTasks', audio)
        self.assertIn('!interrupted, !suspended', audio)

    def test_effects_share_priority_pool(self):
        audio = source('App/AudioEngine.swift')
        self.assertNotIn('voiceCursor', audio)
        self.assertIn('effectPool.admit(priority: cue.priority', audio)
        self.assertIn('effectPool.stopAll()', audio)
        pitched = source('App/PitchedVoice.swift')
        self.assertIn('player.stop()', pitched.split('func stop()')[1])
        self.assertNotIn('AVAudioEngine()', pitched)

    def test_asset_guard_fails_closed(self):
        registry = source('App/RuntimeAssetRegistry.swift')
        self.assertNotIn('?? assetId', registry)
        self.assertNotIn('try!', registry)
        self.assertIn('return unavailable', registry)
        self.assertIn('diagnose(', registry)

    def test_registration_regressions_run_with_exact_historical_source(self):
        workflow = source('.github/workflows/ci.yml')
        job = workflow.split('  spec-parity:', 1)[1].split('\n  app:', 1)[0]
        fetch = 'git fetch --no-tags --depth=1 origin 56bf0224fabcf69bc16abf73f19312bf7838e81a'
        check = 'python3 -B scripts/test_building_registration_source_binding.py'
        self.assertIn(fetch, job)
        self.assertIn(check, job)
        self.assertLess(job.index(fetch), job.index(check))
        self.assertNotIn('continue-on-error:', job)
        self.assertNotIn('|| true', job)

    def test_prop_motion_image_validation_is_wired_with_pillow_required(self):
        workflow = source('.github/workflows/ci.yml')
        job = workflow.split('  spec-parity:', 1)[1].split('\n  app:', 1)[0]
        self.assertIn('scripts/test_validate_prop_motion.py', job)
        self.assertIn('SS_REQUIRE_PILLOW=1', job)
        self.assertIn('scripts/review-requirements.txt', job)
        self.assertNotIn('continue-on-error:', job)

if __name__ == '__main__':
    unittest.main()
