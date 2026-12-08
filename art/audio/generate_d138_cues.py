#!/usr/bin/env python3
"""Deterministic procedural DSP generator for D-138 replacement audio candidates.

Replaces the two legacy approximate-substitution cues flagged in legacy-admission.md:
  1. player_dodge    (~180 ms crisp air-slip whoosh + muted heel push, matching 12-tick Dodge)
  2. extraction_tick (~90 ms crisp civic relay pulse metronome, repeating 1x/sec during 5s Extraction)

100% project-original NumPy synthesis (zero third-party license footprint, deterministic
seeded output, 44.1 kHz 16-bit mono PCM WAV masters). Pass `--aac` on macOS (with
`afconvert`) to also emit AAC `.m4a` delivery files after owner listening sign-off.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import shutil
import struct
import subprocess
import wave
from pathlib import Path
import numpy as np

AUDIO_DIR = Path(__file__).resolve().parent
CAND_DIR = AUDIO_DIR / "candidates"
RUNTIME_ASSETS_DIR = AUDIO_DIR.parent.parent / "Sources" / "SurveillanceCore" / "Resources" / "RuntimeAssets"
SAMPLE_RATE = 44100
ALAC_FRAME_LENGTH = 4096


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
    target_linear = 10.0 ** (target_dbfs / 20.0)
    return samples * (target_linear / peak)


def synthesize_player_dodge() -> np.ndarray:
    """180 ms crisp air-slip whoosh + muted heel push matching the 12-tick Dodge."""
    duration_s = 0.180
    n = int(round(SAMPLE_RATE * duration_s))
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE

    rng = np.random.default_rng(138001)
    white = rng.standard_normal(n)

    # Time-varying swept bandpass via windowed STFT-like overlapping bands:
    # sweeps cleanly from bright air onset (~2600 Hz) down to warm cloth tail (~520 Hz).
    freqs = np.fft.rfftfreq(n, d=1.0 / SAMPLE_RATE)
    spec = np.fft.rfft(white)
    whoosh = np.zeros(n, dtype=np.float64)
    band_centers = [2600.0, 1750.0, 1100.0, 620.0]
    band_peaks_s = [0.022, 0.055, 0.095, 0.135]
    band_widths_s = [0.028, 0.040, 0.048, 0.052]
    for fc, tp, bw in zip(band_centers, band_peaks_s, band_widths_s):
        q_mask = np.exp(-0.5 * ((freqs - fc) / (fc * 0.28)) ** 2)
        band_sig = np.fft.irfft(spec * q_mask, n=n)
        env = np.exp(-0.5 * ((t - tp) / bw) ** 2)
        whoosh += band_sig * env

    # Subtle grounded heel-push thump (145 Hz -> 68 Hz over first 42 ms)
    push_phase = 2.0 * math.pi * np.cumsum(145.0 * np.exp(-t / 0.055) + 65.0) / SAMPLE_RATE
    heel_push = 0.34 * np.sin(push_phase) * np.exp(-t / 0.022)

    # Soft cloth rustle high-shelf air transient
    air_mask = np.exp(-0.5 * ((freqs - 3800.0) / 1100.0) ** 2)
    air = 0.22 * np.fft.irfft(spec * air_mask, n=n) * np.exp(-t / 0.048)

    mix = whoosh + heel_push + air
    mix = _normalize_peak(mix, target_dbfs=-3.0)
    return _cosine_fade(mix, fade_in_ms=6.0, fade_out_ms=36.0)


def synthesize_extraction_tick() -> np.ndarray:
    """90 ms clean civic relay metronome pulse repeating 1x/sec during 5s Extraction."""
    duration_s = 0.090
    n = int(round(SAMPLE_RATE * duration_s))
    t = np.arange(n, dtype=np.float64) / SAMPLE_RATE

    # Crisp civic beacon fifth chord (C6 1046.5 Hz + G6 1568 Hz + subtle C5 523.25 Hz anchor)
    body = (
        0.58 * np.sin(2.0 * math.pi * 1046.50 * t) * np.exp(-t / 0.028)
        + 0.28 * np.sin(2.0 * math.pi * 1567.98 * t) * np.exp(-t / 0.019)
        + 0.22 * np.sin(2.0 * math.pi * 523.25 * t) * np.exp(-t / 0.032)
    )

    # Short mechanical civic relay contact click (first 9 ms)
    rng = np.random.default_rng(138002)
    click_noise = rng.standard_normal(n)
    freqs = np.fft.rfftfreq(n, d=1.0 / SAMPLE_RATE)
    click_mask = np.exp(-0.5 * ((freqs - 2850.0) / 650.0) ** 2)
    click = 0.35 * np.fft.irfft(np.fft.rfft(click_noise) * click_mask, n=n) * np.exp(-t / 0.0045)

    mix = body + click
    mix = _normalize_peak(mix, target_dbfs=-4.0)
    return _cosine_fade(mix, fade_in_ms=3.0, fade_out_ms=18.0)


def write_wav_pcm16(path: Path, samples: np.ndarray) -> str:
    path.parent.mkdir(parents=True, exist_ok=True)
    clipped = np.clip(samples, -1.0, 1.0)
    pcm = np.round(clipped * 32767.0).astype("<i2")
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(pcm.tobytes())
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _box(box_type: bytes, payload: bytes) -> bytes:
    return struct.pack(">I4s", 8 + len(payload), box_type) + payload


def _encode_alac_uncompressed_mono_packet(pcm_chunk: np.ndarray) -> bytes:
    """Encode a mono 16-bit PCM chunk into an Apple ALAC uncompressed-escape packet."""
    count = int(len(pcm_chunk))
    has_size = 1 if count != ALAC_FRAME_LENGTH else 0
    buf = bytearray()
    acc = 0
    bits = 0

    def push(val: int, nbits: int) -> None:
        nonlocal acc, bits
        acc = (acc << nbits) | (val & ((1 << nbits) - 1))
        bits += nbits
        while bits >= 8:
            bits -= 8
            buf.append((acc >> bits) & 0xFF)
            acc &= (1 << bits) - 1

    push(0, 3)         # ID_SCE (mono)
    push(0, 4)         # elementInstanceTag
    push(0, 12)        # unused
    push(has_size, 1)  # hasSize
    push(0, 2)         # unusedBytes
    push(1, 1)         # isNotCompressed = 1 (lossless verbatim PCM)
    if has_size:
        push(count, 32)
    for sample in pcm_chunk.tolist():
        push(int(sample) & 0xFFFF, 16)
    push(7, 3)         # ID_END
    if bits > 0:
        buf.append((acc << (8 - bits)) & 0xFF)
    return bytes(buf)


def write_alac_m4a_pcm16(path: Path, samples: np.ndarray) -> str:
    """Write a deterministic lossless Apple ALAC .m4a (44.1 kHz, 16-bit mono)."""
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = np.round(np.clip(samples, -1.0, 1.0) * 32767.0).astype(">i2")
    total_samples = int(len(pcm))

    packets: list[bytes] = []
    durations: list[int] = []
    for offset in range(0, total_samples, ALAC_FRAME_LENGTH):
        chunk = pcm[offset : offset + ALAC_FRAME_LENGTH]
        packets.append(_encode_alac_uncompressed_mono_packet(chunk))
        durations.append(int(len(chunk)))

    max_frame_bytes = max(len(p) for p in packets)
    avg_bitrate = int(round((sum(len(p) for p in packets) * 8.0 * SAMPLE_RATE) / total_samples))

    ftyp = _box(b"ftyp", b"M4A \x00\x00\x00\x00M4A mp42isom")

    # ALACSpecificConfig (24 bytes) wrapped in full box `alac` (36 bytes)
    alac_cfg = struct.pack(
        ">IBBBBBBHIII",
        ALAC_FRAME_LENGTH,  # frameLength
        0,                  # compatibleVersion
        16,                 # bitDepth
        40,                 # pb
        10,                 # mb
        14,                 # kb
        1,                  # numChannels (mono)
        255,                # maxRun
        max_frame_bytes,    # maxFrameBytes
        avg_bitrate,        # avgBitRate
        SAMPLE_RATE,        # sampleRate
    )
    alac_inner = _box(b"alac", b"\x00\x00\x00\x00" + alac_cfg)
    alac_entry = _box(
        b"alac",
        b"\x00" * 6
        + struct.pack(">H", 1)                 # data_reference_index
        + b"\x00" * 8
        + struct.pack(">HH", 1, 16)            # channelcount=1, samplesize=16
        + b"\x00" * 4
        + struct.pack(">I", SAMPLE_RATE << 16) # 16.16 fixed-point sampleRate
        + alac_inner,
    )
    stsd = _box(b"stsd", struct.pack(">II", 0, 1) + alac_entry)

    # Run-length encode stts entries
    stts_runs: list[tuple[int, int]] = []
    for dur in durations:
        if stts_runs and stts_runs[-1][1] == dur:
            stts_runs[-1] = (stts_runs[-1][0] + 1, dur)
        else:
            stts_runs.append((1, dur))
    stts = _box(
        b"stts",
        struct.pack(">II", 0, len(stts_runs))
        + b"".join(struct.pack(">II", cnt, dur) for cnt, dur in stts_runs),
    )
    stsc = _box(b"stsc", struct.pack(">IIIII", 0, 1, 1, len(packets), 1))
    stsz = _box(
        b"stsz",
        struct.pack(">III", 0, 0, len(packets))
        + b"".join(struct.pack(">I", len(p)) for p in packets),
    )

    def build_moov(mdat_data_offset: int) -> bytes:
        stco = _box(b"stco", struct.pack(">III", 0, 1, mdat_data_offset))
        stbl = _box(b"stbl", stsd + stts + stsc + stsz + stco)
        dref = _box(b"dref", struct.pack(">II", 0, 1) + _box(b"url ", struct.pack(">I", 1)))
        dinf = _box(b"dinf", dref)
        smhd = _box(b"smhd", b"\x00" * 8)
        minf = _box(b"minf", smhd + dinf + stbl)
        hdlr = _box(b"hdlr", b"\x00" * 8 + b"soun" + b"\x00" * 12 + b"SoundHandler\x00")
        mdhd = _box(b"mdhd", struct.pack(">IIIIIHH", 0, 0, 0, SAMPLE_RATE, total_samples, 0x55C4, 0))
        mdia = _box(b"mdia", mdhd + hdlr + minf)
        duration_ms = int(round(total_samples * 1000.0 / SAMPLE_RATE))
        matrix = struct.pack(">9I", 0x00010000, 0, 0, 0, 0x00010000, 0, 0, 0, 0x40000000)
        tkhd = _box(
            b"tkhd",
            struct.pack(">IIIIII", 0x00000003, 0, 0, 1, 0, duration_ms)
            + b"\x00" * 8
            + struct.pack(">HHHH", 0, 0, 0x0100, 0)
            + matrix
            + struct.pack(">II", 0, 0),
        )
        trak = _box(b"trak", tkhd + mdia)
        mvhd = _box(
            b"mvhd",
            struct.pack(">IIIII", 0, 0, 0, 1000, duration_ms)
            + struct.pack(">IH", 0x00010000, 0x0100)
            + b"\x00" * 10
            + matrix
            + b"\x00" * 24
            + struct.pack(">I", 2),
        )
        return _box(b"moov", mvhd + trak)

    placeholder_moov = build_moov(0)
    mdat_data_offset = len(ftyp) + len(placeholder_moov) + 8
    moov = build_moov(mdat_data_offset)
    mdat = _box(b"mdat", b"".join(packets))
    data = ftyp + moov + mdat
    path.write_bytes(data)
    return hashlib.sha256(data).hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out-dir", type=Path, default=CAND_DIR)
    parser.add_argument("--aac", action="store_true", help="Also encode .m4a AAC via macOS afconvert or ffmpeg")
    parser.add_argument("--admit", action="store_true", help="Write lossless ALAC .m4a masters into RuntimeAssets/ and mark provenance ADMITTED_D138")
    args = parser.parse_args()

    out_dir: Path = args.out_dir
    out_dir.mkdir(parents=True, exist_ok=True)

    cues = {
        "player_dodge": (synthesize_player_dodge(), 180),
        "extraction_tick": (synthesize_extraction_tick(), 90),
    }

    records = {}
    for cue_id, (samples, target_ms) in cues.items():
        wav_path = out_dir / f"{cue_id}_candidate.wav"
        wav_sha = write_wav_pcm16(wav_path, samples)
        peak_db = 20.0 * math.log10(max(1e-9, float(np.max(np.abs(samples)))))
        rec = {
            "candidateWav": f"art/audio/candidates/{wav_path.name}",
            "wavSha256": wav_sha,
            "sampleRateHz": SAMPLE_RATE,
            "channels": 1,
            "bitDepth": 16,
            "durationMs": target_ms,
            "peakDbfs": round(peak_db, 2),
            "replacesApproximateCue": (
                "sfx_san_francisco_hidden_sensor_fog.m4a"
                if cue_id == "player_dodge"
                else "sfx_interactable_activate.m4a"
            ),
        }
        if args.admit:
            m4a_path = RUNTIME_ASSETS_DIR / f"{cue_id}.m4a"
            m4a_sha = write_alac_m4a_pcm16(m4a_path, samples)
            rec["admittedM4a"] = f"Sources/SurveillanceCore/Resources/RuntimeAssets/{m4a_path.name}"
            rec["m4aSha256"] = m4a_sha
            rec["codec"] = "alac"
            print(f"Admitted {m4a_path.name} (ALAC lossless, {m4a_path.stat().st_size} bytes, sha256={m4a_sha})")
        elif args.aac:
            m4a_path = out_dir / f"{cue_id}_candidate.m4a"
            if shutil.which("afconvert"):
                subprocess.run(
                    ["afconvert", "-f", "m4af", "-d", "aac", "-b", "128000", str(wav_path), str(m4a_path)],
                    check=True,
                )
            elif shutil.which("ffmpeg"):
                subprocess.run(
                    ["ffmpeg", "-y", "-i", str(wav_path), "-c:a", "aac", "-b:a", "128k", str(m4a_path)],
                    check=True,
                )
            else:
                raise RuntimeError("Neither afconvert nor ffmpeg is installed for --aac export")
            rec["candidateM4a"] = f"art/audio/candidates/{m4a_path.name}"
            rec["m4aSha256"] = hashlib.sha256(m4a_path.read_bytes()).hexdigest()
        records[cue_id] = rec
        print(f"Synthesized {wav_path.name} ({target_ms} ms, peak {peak_db:.2f} dBFS, sha256={wav_sha[:12]})")

    if out_dir == CAND_DIR:
        prov = {
            "schemaVersion": "asset-provenance-001",
            "decisionId": "D-138",
            "creator": "Zero State LLC (deterministic Python/NumPy procedural DSP synthesis)",
            "creationDate": "2026-12-01",
            "tool": "Python + NumPy procedural DSP (lossless ALAC .m4a master)",
            "generatorScript": "art/audio/generate_d138_cues.py",
            "license": "Owned original work product, Zero State LLC (zero third-party audio dependency)",
            "commercialUseBasis": "100% project-original mathematical waveform synthesis",
            "prohibitedReferenceConfirmed": True,
            "familyStatus": "ADMITTED_D138" if args.admit else "CANDIDATE_AWAITING_OWNER_LISTENING_APPROVAL",
            "candidates": records,
        }
        (AUDIO_DIR / "provenance.json").write_text(json.dumps(prov, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
