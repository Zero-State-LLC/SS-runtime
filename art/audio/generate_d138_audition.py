#!/usr/bin/env python3
"""Generate a 3-variant A/B audition bundle for D-138 procedural replacement cues.

Emits three distinct, deterministic 44.1 kHz 16-bit mono PCM WAV variants
(`subtle`, `crisp`, `punchy`) for both `player_dodge` (~180 ms) and
`extraction_tick` (~90 ms) plus a self-contained `index.html` audition page
under `art/audio/audition/`.

Leaves `art/audio/candidates/` and `art/audio/provenance.json` untouched until
owner listening sign-off selects the winning variant for `.m4a` admission.
"""
from __future__ import annotations

import hashlib
import json
import math
import wave
from pathlib import Path
import numpy as np

AUDIO_DIR = Path(__file__).resolve().parent
AUDITION_DIR = AUDIO_DIR / "audition"
SAMPLE_RATE = 44100


def _cosine_fade(samples: np.ndarray, fade_in_ms: float, fade_out_ms: float) -> np.ndarray:
    out = samples.copy()
    n_in = min(len(out), int(SAMPLE_RATE * fade_in_ms / 1000.0))
    n_out = min(len(out), int(SAMPLE_RATE * fade_out_ms / 1000.0))
    if n_in > 0:
        out[:n_in] *= 0.5 * (1.0 - np.cos(np.pi * np.arange(n_in) / n_in))
    if n_out > 0:
        out[-n_out:] *= 0.5 * (1.0 + np.cos(np.pi * np.arange(n_out) / n_out))
    return out


def _normalize_peak(samples: np.ndarray, target_dbfs: float) -> np.ndarray:
    samples = samples - float(np.mean(samples))
    peak = float(np.max(np.abs(samples)))
    if peak < 1e-9:
        return samples
    return samples * ((10.0 ** (target_dbfs / 20.0)) / peak)


def synthesize_player_dodge_variant(variant: str) -> np.ndarray:
    """Synthesize a ~180 ms `player_dodge` variant (`subtle`, `crisp`, or `punchy`)."""
    duration_s = 0.180
    n = int(round(SAMPLE_RATE * duration_s))
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    freqs = np.fft.rfftfreq(n, d=1.0 / SAMPLE_RATE)

    if variant == "subtle":
        # Restrained cloth-slip air sweep, soft low heel push, dark-civic warmth.
        rng = np.random.default_rng(138101)
        spec = np.fft.rfft(rng.standard_normal(n))
        whoosh = np.zeros(n, dtype=np.float64)
        for fc, tp, bw in zip([2100.0, 1350.0, 820.0, 460.0], [0.025, 0.060, 0.100, 0.140], [0.032, 0.044, 0.052, 0.055]):
            q_mask = np.exp(-0.5 * ((freqs - fc) / (fc * 0.30)) ** 2)
            whoosh += np.fft.irfft(spec * q_mask, n=n) * np.exp(-0.5 * ((t - tp) / bw) ** 2)
        push_phase = 2.0 * math.pi * np.cumsum(115.0 * np.exp(-t / 0.050) + 58.0) / SAMPLE_RATE
        heel_push = 0.24 * np.sin(push_phase) * np.exp(-t / 0.024)
        air_mask = np.exp(-0.5 * ((freqs - 3100.0) / 900.0) ** 2)
        air = 0.14 * np.fft.irfft(spec * air_mask, n=n) * np.exp(-t / 0.045)
        mix = _normalize_peak(whoosh + heel_push + air, target_dbfs=-3.8)
        return _cosine_fade(mix, fade_in_ms=7.0, fade_out_ms=42.0)

    if variant == "crisp":
        # Balanced D-138 baseline: clean air-slip sweep + grounded heel push.
        rng = np.random.default_rng(138001)
        spec = np.fft.rfft(rng.standard_normal(n))
        whoosh = np.zeros(n, dtype=np.float64)
        for fc, tp, bw in zip([2600.0, 1750.0, 1100.0, 620.0], [0.022, 0.055, 0.095, 0.135], [0.028, 0.040, 0.048, 0.052]):
            q_mask = np.exp(-0.5 * ((freqs - fc) / (fc * 0.28)) ** 2)
            whoosh += np.fft.irfft(spec * q_mask, n=n) * np.exp(-0.5 * ((t - tp) / bw) ** 2)
        push_phase = 2.0 * math.pi * np.cumsum(145.0 * np.exp(-t / 0.055) + 65.0) / SAMPLE_RATE
        heel_push = 0.34 * np.sin(push_phase) * np.exp(-t / 0.022)
        air_mask = np.exp(-0.5 * ((freqs - 3800.0) / 1100.0) ** 2)
        air = 0.22 * np.fft.irfft(spec * air_mask, n=n) * np.exp(-t / 0.048)
        mix = _normalize_peak(whoosh + heel_push + air, target_dbfs=-3.0)
        return _cosine_fade(mix, fade_in_ms=6.0, fade_out_ms=36.0)

    if variant == "punchy":
        # Tactile kinetic dash: snappy boot-snap transient + faster bright-to-tight sweep.
        rng = np.random.default_rng(138103)
        spec = np.fft.rfft(rng.standard_normal(n))
        whoosh = np.zeros(n, dtype=np.float64)
        for fc, tp, bw in zip([3200.0, 2050.0, 1200.0, 680.0], [0.016, 0.045, 0.082, 0.122], [0.022, 0.032, 0.040, 0.046]):
            q_mask = np.exp(-0.5 * ((freqs - fc) / (fc * 0.25)) ** 2)
            whoosh += np.fft.irfft(spec * q_mask, n=n) * np.exp(-0.5 * ((t - tp) / bw) ** 2)
        push_phase = 2.0 * math.pi * np.cumsum(185.0 * np.exp(-t / 0.040) + 72.0) / SAMPLE_RATE
        heel_push = 0.52 * np.sin(push_phase) * np.exp(-t / 0.019)
        air_mask = np.exp(-0.5 * ((freqs - 4600.0) / 1200.0) ** 2)
        air = 0.30 * np.fft.irfft(spec * air_mask, n=n) * np.exp(-t / 0.034)
        mix = _normalize_peak(whoosh + heel_push + air, target_dbfs=-2.5)
        return _cosine_fade(mix, fade_in_ms=4.0, fade_out_ms=32.0)

    raise ValueError(f"Unknown player_dodge variant: {variant}")


def synthesize_extraction_tick_variant(variant: str) -> np.ndarray:
    """Synthesize a ~90 ms `extraction_tick` variant (`subtle`, `crisp`, or `punchy`)."""
    duration_s = 0.090
    n = int(round(SAMPLE_RATE * duration_s))
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE
    freqs = np.fft.rfftfreq(n, d=1.0 / SAMPLE_RATE)

    if variant == "subtle":
        # Warm muted civic pulse (A5 880 Hz + E6 1318.5 Hz + gentle relay tap).
        body = (
            0.62 * np.sin(2.0 * math.pi * 880.00 * t) * np.exp(-t / 0.030)
            + 0.20 * np.sin(2.0 * math.pi * 1318.51 * t) * np.exp(-t / 0.020)
            + 0.28 * np.sin(2.0 * math.pi * 440.00 * t) * np.exp(-t / 0.034)
        )
        rng = np.random.default_rng(138201)
        click_mask = np.exp(-0.5 * ((freqs - 2100.0) / 520.0) ** 2)
        click = 0.22 * np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * click_mask, n=n) * np.exp(-t / 0.005)
        mix = _normalize_peak(body + click, target_dbfs=-4.5)
        return _cosine_fade(mix, fade_in_ms=4.0, fade_out_ms=22.0)

    if variant == "crisp":
        # Balanced D-138 baseline: C6 + G6 + C5 civic beacon + relay contact click.
        body = (
            0.58 * np.sin(2.0 * math.pi * 1046.50 * t) * np.exp(-t / 0.028)
            + 0.28 * np.sin(2.0 * math.pi * 1567.98 * t) * np.exp(-t / 0.019)
            + 0.22 * np.sin(2.0 * math.pi * 523.25 * t) * np.exp(-t / 0.032)
        )
        rng = np.random.default_rng(138002)
        click_mask = np.exp(-0.5 * ((freqs - 2850.0) / 650.0) ** 2)
        click = 0.35 * np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * click_mask, n=n) * np.exp(-t / 0.0045)
        mix = _normalize_peak(body + click, target_dbfs=-4.0)
        return _cosine_fade(mix, fade_in_ms=3.0, fade_out_ms=18.0)

    if variant == "punchy":
        # High-urgency extraction transponder: bright D6 + A6 lock tone + crisp solenoid snap.
        body = (
            0.54 * np.sin(2.0 * math.pi * 1174.66 * t) * np.exp(-t / 0.022)
            + 0.34 * np.sin(2.0 * math.pi * 1760.00 * t) * np.exp(-t / 0.015)
            + 0.24 * np.sin(2.0 * math.pi * 587.33 * t) * np.exp(-t / 0.026)
        )
        rng = np.random.default_rng(138203)
        click_mask = np.exp(-0.5 * ((freqs - 3600.0) / 780.0) ** 2)
        click = 0.50 * np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * click_mask, n=n) * np.exp(-t / 0.0035)
        mix = _normalize_peak(body + click, target_dbfs=-3.0)
        return _cosine_fade(mix, fade_in_ms=2.0, fade_out_ms=16.0)

    raise ValueError(f"Unknown extraction_tick variant: {variant}")


def write_wav_pcm16(path: Path, samples: np.ndarray) -> str:
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = np.round(np.clip(samples, -1.0, 1.0) * 32767.0).astype("<i2")
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(pcm.tobytes())
    return hashlib.sha256(path.read_bytes()).hexdigest()


def render_html(manifest: dict) -> str:
    cards = []
    for cue_id, meta in manifest["cues"].items():
        rows = []
        for variant, info in meta["variants"].items():
            loop_btn = (
                f'<button onclick="playFiveTick(\'{info["file"]}\')">Play 5× 1s Extraction Loop</button>'
                if cue_id == "extraction_tick"
                else ""
            )
            rows.append(
                f"""<div class="variant">
                  <strong>{variant.upper()}</strong> — {info["description"]}
                  <div class="meta">{info["durationMs"]} ms · peak {info["peakDbfs"]} dBFS · sha256 {info["wavSha256"][:12]}</div>
                  <audio controls preload="auto" src="{info["file"]}"></audio>
                  {loop_btn}
                </div>"""
            )
        cards.append(
            f"""<section class="card">
              <h2>{cue_id}</h2>
              <p>{meta["purpose"]}</p>
              {"".join(rows)}
            </section>"""
        )
    return f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <title>D-138 Procedural Audio Audition — Surveillance Survivor</title>
  <style>
    body {{ font-family: -apple-system, BlinkMacSystemFont, sans-serif; background: #14171c; color: #e8ecf2; max-width: 820px; margin: 2rem auto; padding: 0 1rem; }}
    h1 {{ font-size: 1.4rem; margin-bottom: 0.25rem; }}
    .sub {{ color: #9aa6b8; margin-bottom: 1.5rem; }}
    .card {{ background: #1d222b; border: 1px solid #2e3645; border-radius: 10px; padding: 1.25rem; margin-bottom: 1.25rem; }}
    .variant {{ background: #141820; border: 1px solid #2a3140; border-radius: 8px; padding: 0.85rem; margin-top: 0.75rem; }}
    .meta {{ font-size: 0.82rem; color: #8c98aa; margin: 0.25rem 0 0.5rem; }}
    audio {{ width: 100%; height: 34px; }}
    button {{ margin-top: 0.45rem; background: #2c4a73; color: #fff; border: 0; border-radius: 6px; padding: 0.4rem 0.75rem; cursor: pointer; }}
    button:hover {{ background: #3a6094; }}
  </style>
</head>
<body>
  <h1>D-138 Procedural Audio A/B Audition</h1>
  <p class="sub">100% project-original NumPy DSP candidates (44.1 kHz 16-bit mono). Pick one winner per cue for <code>.m4a</code> admission.</p>
  {"".join(cards)}
  <script>
    function playFiveTick(src) {{
      let count = 0;
      const fire = () => {{
        const a = new Audio(src);
        a.play();
        count += 1;
        if (count < 5) setTimeout(fire, 1000);
      }};
      fire();
    }}
  </script>
</body>
</html>
"""


def main() -> None:
    AUDITION_DIR.mkdir(parents=True, exist_ok=True)
    specs = {
        "player_dodge": {
            "purpose": "180 ms air-slip whoosh + grounded heel push matching the 12-tick Dodge (replaces sfx_san_francisco_hidden_sensor_fog.m4a).",
            "durationMs": 180,
            "fn": synthesize_player_dodge_variant,
            "descriptions": {
                "subtle": "Restrained cloth-slip sweep with soft heel push and dark-civic warmth.",
                "crisp": "Balanced D-138 baseline: clean air-slip sweep + grounded heel push.",
                "punchy": "Snappy kinetic dash with pronounced boot-snap transient and tighter sweep.",
            },
        },
        "extraction_tick": {
            "purpose": "90 ms civic relay metronome repeating 1×/sec during 5 s Extraction (replaces sfx_interactable_activate.m4a).",
            "durationMs": 90,
            "fn": synthesize_extraction_tick_variant,
            "descriptions": {
                "subtle": "Warm muted A5/E6 civic pulse with gentle relay tap.",
                "crisp": "Balanced D-138 baseline: C6/G6/C5 civic beacon + relay contact click.",
                "punchy": "High-urgency D6/A6 transponder lock tone with crisp solenoid snap.",
            },
        },
    }

    manifest = {"schemaVersion": "audio-audition-001", "decisionId": "D-138", "cues": {}}
    for cue_id, spec in specs.items():
        variants = {}
        for variant in ("subtle", "crisp", "punchy"):
            samples = spec["fn"](variant)
            filename = f"{cue_id}_{variant}.wav"
            wav_path = AUDITION_DIR / filename
            sha = write_wav_pcm16(wav_path, samples)
            peak_db = 20.0 * math.log10(max(1e-9, float(np.max(np.abs(samples)))))
            variants[variant] = {
                "file": filename,
                "wavSha256": sha,
                "durationMs": spec["durationMs"],
                "peakDbfs": round(peak_db, 2),
                "description": spec["descriptions"][variant],
            }
            print(f"Synthesized audition/{filename} ({spec['durationMs']} ms, peak {peak_db:.2f} dBFS, sha256={sha[:12]})")
        manifest["cues"][cue_id] = {"purpose": spec["purpose"], "variants": variants}

    (AUDITION_DIR / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    (AUDITION_DIR / "index.html").write_text(render_html(manifest), encoding="utf-8")


if __name__ == "__main__":
    main()
