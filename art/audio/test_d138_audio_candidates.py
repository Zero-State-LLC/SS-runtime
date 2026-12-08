#!/usr/bin/env python3
"""Unit tests for D-138 procedural DSP replacement audio candidates."""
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
CAND_DIR = AUDIO_DIR / "candidates"


def _load_gen():
    spec = importlib.util.spec_from_file_location("gen_d138", AUDIO_DIR / "generate_d138_cues.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class D138AudioCandidateTests(unittest.TestCase):
    def test_candidates_are_deterministic_and_match_provenance(self) -> None:
        gen = _load_gen()
        prov = json.loads((AUDIO_DIR / "provenance.json").read_text(encoding="utf-8"))
        self.assertEqual(prov["decisionId"], "D-138")
        self.assertTrue(prov["prohibitedReferenceConfirmed"])
        self.assertEqual(prov["familyStatus"], "ADMITTED_D138")

        with tempfile.TemporaryDirectory() as td:
            out = Path(td)
            for cue_id, fn, expected_ms in [
                ("player_dodge", gen.synthesize_player_dodge, 180),
                ("extraction_tick", gen.synthesize_extraction_tick, 90),
            ]:
                with self.subTest(cue=cue_id):
                    s1 = fn()
                    s2 = fn()
                    self.assertTrue(np.array_equal(s1, s2), f"{cue_id} not deterministic")
                    tmp_wav = out / f"{cue_id}_candidate.wav"
                    sha = gen.write_wav_pcm16(tmp_wav, s1)
                    disk_wav = CAND_DIR / f"{cue_id}_candidate.wav"
                    self.assertTrue(disk_wav.is_file(), f"Missing {disk_wav}")
                    self.assertEqual(sha, hashlib.sha256(disk_wav.read_bytes()).hexdigest())
                    self.assertEqual(sha, prov["candidates"][cue_id]["wavSha256"])

                    tmp_m4a = out / f"{cue_id}.m4a"
                    m4a_sha = gen.write_alac_m4a_pcm16(tmp_m4a, s1)
                    disk_m4a = gen.RUNTIME_ASSETS_DIR / f"{cue_id}.m4a"
                    self.assertTrue(disk_m4a.is_file(), f"Missing {disk_m4a}")
                    self.assertEqual(m4a_sha, hashlib.sha256(disk_m4a.read_bytes()).hexdigest())
                    self.assertEqual(m4a_sha, prov["candidates"][cue_id]["m4aSha256"])

                    with wave.open(str(disk_wav), "rb") as wf:
                        self.assertEqual(wf.getnchannels(), 1)
                        self.assertEqual(wf.getsampwidth(), 2)
                        self.assertEqual(wf.getframerate(), 44100)
                        dur_ms = wf.getnframes() / wf.getframerate() * 1000.0
                        self.assertAlmostEqual(dur_ms, expected_ms, delta=1.0)
                        pcm = np.frombuffer(wf.readframes(wf.getnframes()), dtype="<i2").astype(np.float64) / 32767.0
                    peak = float(np.max(np.abs(pcm)))
                    self.assertLess(peak, 0.90, f"{cue_id} exceeds -1 dBFS headroom: {peak}")
                    self.assertGreater(peak, 0.45, f"{cue_id} is too quiet: {peak}")
                    self.assertLess(float(np.max(np.abs(pcm[:8]))), 0.01, f"{cue_id} start click")
                    self.assertLess(float(np.max(np.abs(pcm[-8:]))), 0.01, f"{cue_id} end click")


if __name__ == "__main__":
    unittest.main()
