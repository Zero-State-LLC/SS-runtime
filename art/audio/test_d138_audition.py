#!/usr/bin/env python3
"""Unit tests for the D-138 3-variant procedural audio A/B audition bundle."""
from __future__ import annotations

import hashlib
import importlib.util
import json
import tempfile
import unittest
import wave
from pathlib import Path
import numpy as np

AUDIO_DIR = Path(__file__).resolve().parent
AUDITION_DIR = AUDIO_DIR / "audition"


def _load_mod():
    spec = importlib.util.spec_from_file_location("gen_d138_audition", AUDIO_DIR / "generate_d138_audition.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class D138AudioAuditionTests(unittest.TestCase):
    def test_all_six_variants_deterministic_distinct_and_click_free(self) -> None:
        mod = _load_mod()
        manifest = json.loads((AUDITION_DIR / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["decisionId"], "D-138")
        self.assertTrue((AUDITION_DIR / "index.html").is_file())

        with tempfile.TemporaryDirectory() as td:
            out = Path(td)
            for cue_id, fn, expected_ms in [
                ("player_dodge", mod.synthesize_player_dodge_variant, 180),
                ("extraction_tick", mod.synthesize_extraction_tick_variant, 90),
            ]:
                seen_hashes = set()
                for variant in ("subtle", "crisp", "punchy"):
                    with self.subTest(cue=cue_id, variant=variant):
                        s1 = fn(variant)
                        s2 = fn(variant)
                        self.assertTrue(np.array_equal(s1, s2), f"{cue_id}/{variant} not deterministic")
                        sha = mod.write_wav_pcm16(out / f"{cue_id}_{variant}.wav", s1)
                        disk = AUDITION_DIR / f"{cue_id}_{variant}.wav"
                        self.assertTrue(disk.is_file())
                        self.assertEqual(sha, hashlib.sha256(disk.read_bytes()).hexdigest())
                        self.assertEqual(sha, manifest["cues"][cue_id]["variants"][variant]["wavSha256"])
                        seen_hashes.add(sha)

                        with wave.open(str(disk), "rb") as wf:
                            self.assertEqual(wf.getnchannels(), 1)
                            self.assertEqual(wf.getsampwidth(), 2)
                            self.assertEqual(wf.getframerate(), 44100)
                            self.assertAlmostEqual(wf.getnframes() / wf.getframerate() * 1000.0, expected_ms, delta=1.0)
                            pcm = np.frombuffer(wf.readframes(wf.getnframes()), dtype="<i2").astype(np.float64) / 32767.0
                        peak = float(np.max(np.abs(pcm)))
                        self.assertLess(peak, 0.90)
                        self.assertGreater(peak, 0.40)
                        self.assertLess(float(np.max(np.abs(pcm[:8]))), 0.01)
                        self.assertLess(float(np.max(np.abs(pcm[-8:]))), 0.01)
                self.assertEqual(len(seen_hashes), 3, f"{cue_id} variants must be distinct")


if __name__ == "__main__":
    unittest.main()
