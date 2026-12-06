#!/usr/bin/env python3
"""Procedural CC0 Ogg Vorbis SFX synthesizer for LibreOkey desktop client.

Generates 8 clean, pleasant, ultra-lightweight tabletop audio clips in
`assets/audio/` using Python stdlib waveform synthesis + `oggenc` / `ffmpeg`.
"""

from __future__ import annotations

import math
import os
import random
import shutil
import struct
import subprocess
import tempfile
import wave
from pathlib import Path

SAMPLE_RATE = 22050
REPO_ROOT = Path(__file__).resolve().parent.parent
AUDIO_DIR = REPO_ROOT / "assets" / "audio"


def clamp(v: float, lo: float = -1.0, hi: float = 1.0) -> float:
    return max(lo, min(hi, v))


def normalize(samples: list[float], peak: float = 0.82) -> list[float]:
    max_abs = max((abs(s) for s in samples), default=0.0)
    if max_abs < 1e-9:
        return samples
    scale = peak / max_abs
    return [clamp(s * scale) for s in samples]


def apply_fade(samples: list[float], fade_in_ms: float = 2.0, fade_out_ms: float = 8.0) -> list[float]:
    n = len(samples)
    fi = min(n, max(1, int(SAMPLE_RATE * fade_in_ms / 1000.0)))
    fo = min(n, max(1, int(SAMPLE_RATE * fade_out_ms / 1000.0)))
    out = list(samples)
    for i in range(fi):
        out[i] *= i / fi
    for i in range(fo):
        idx = n - 1 - i
        if idx >= 0:
            out[idx] *= i / fo
    return out


def lowpass_one_pole(samples: list[float], cutoff_hz: float) -> list[float]:
    rc = 1.0 / (2.0 * math.pi * cutoff_hz)
    dt = 1.0 / SAMPLE_RATE
    alpha = dt / (rc + dt)
    out = [0.0] * len(samples)
    prev = 0.0
    for i, x in enumerate(samples):
        prev = prev + alpha * (x - prev)
        out[i] = prev
    return out


def mix_at(buf: list[float], clip: list[float], offset_sec: float, gain: float = 1.0) -> None:
    start = int(offset_sec * SAMPLE_RATE)
    for i, s in enumerate(clip):
        idx = start + i
        if 0 <= idx < len(buf):
            buf[idx] += s * gain


def wood_click(duration_s: float, base_hz: float, decay: float, noise_amt: float, seed: int) -> list[float]:
    rng = random.Random(seed)
    n = int(SAMPLE_RATE * duration_s)
    noise = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    noise = lowpass_one_pole(noise, base_hz * 1.9)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.exp(-t * decay)
        tone = (
            0.65 * math.sin(2.0 * math.pi * base_hz * t)
            + 0.25 * math.sin(2.0 * math.pi * (base_hz * 1.54) * t)
            + 0.10 * math.sin(2.0 * math.pi * (base_hz * 2.41) * t)
        )
        n_env = math.exp(-t * (decay * 2.3))
        out.append(tone * env + noise[i] * noise_amt * n_env)
    return apply_fade(out, 1.5, 6.0)


def marimba_note(freq_hz: float, duration_s: float, decay: float = 6.5, bright: float = 0.22) -> list[float]:
    n = int(SAMPLE_RATE * duration_s)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        attack = min(1.0, t / 0.006)
        env1 = math.exp(-t * decay)
        env2 = math.exp(-t * (decay * 2.1))
        env3 = math.exp(-t * (decay * 3.4))
        s = (
            1.00 * math.sin(2.0 * math.pi * freq_hz * t) * env1
            + bright * math.sin(2.0 * math.pi * (freq_hz * 2.0) * t) * env2
            + (bright * 0.55) * math.sin(2.0 * math.pi * (freq_hz * 3.98) * t) * env3
        )
        out.append(s * attack)
    return apply_fade(out, 2.0, 12.0)


def synth_tile_select() -> list[float]:
    """Soft tactile wooden click for selecting/focusing a tile."""
    clip = wood_click(0.065, base_hz=860.0, decay=68.0, noise_amt=0.30, seed=101)
    return normalize(clip, 0.72)


def synth_tile_draw() -> list[float]:
    """Crisp wooden slide + gentle lift tap for drawing a tile."""
    n = int(SAMPLE_RATE * 0.145)
    buf = [0.0] * n
    rng = random.Random(202)
    # Soft wood-on-felt brush slide
    slide_n = int(SAMPLE_RATE * 0.095)
    raw_slide = [rng.uniform(-1.0, 1.0) for _ in range(slide_n)]
    slide = lowpass_one_pole(raw_slide, 1500.0)
    for i in range(slide_n):
        t = i / SAMPLE_RATE
        env = math.sin(math.pi * (i / max(1, slide_n - 1))) ** 1.4
        buf[i] += slide[i] * env * 0.34
    # Crisp light wooden tap at end of slide
    tap = wood_click(0.070, base_hz=1020.0, decay=58.0, noise_amt=0.25, seed=203)
    mix_at(buf, tap, 0.048, gain=0.88)
    return normalize(apply_fade(buf, 3.0, 10.0), 0.76)


def synth_tile_discard() -> list[float]:
    """Distinct double-contact tabletop wooden clack on felt."""
    n = int(SAMPLE_RATE * 0.135)
    buf = [0.0] * n
    primary = wood_click(0.085, base_hz=620.0, decay=46.0, noise_amt=0.38, seed=301)
    bounce = wood_click(0.055, base_hz=760.0, decay=64.0, noise_amt=0.24, seed=302)
    mix_at(buf, primary, 0.000, gain=1.0)
    mix_at(buf, bounce, 0.032, gain=0.42)
    return normalize(apply_fade(buf, 1.5, 10.0), 0.82)


def synth_tile_sort() -> list[float]:
    """Gentle 5-tile ascending wooden cascade when sorting the Istaka."""
    n = int(SAMPLE_RATE * 0.28)
    buf = [0.0] * n
    freqs = [720.0, 810.0, 910.0, 1020.0, 1140.0]
    for idx, f in enumerate(freqs):
        tap = wood_click(0.060, base_hz=f, decay=62.0, noise_amt=0.24, seed=400 + idx)
        mix_at(buf, tap, idx * 0.042, gain=0.68 + idx * 0.06)
    return normalize(apply_fade(buf, 2.0, 12.0), 0.78)


def synth_meld_open() -> list[float]:
    """Warm ascending C-major triad wooden marimba chime for opening 101 melds."""
    n = int(SAMPLE_RATE * 0.42)
    buf = [0.0] * n
    notes = [(523.25, 0.00), (659.25, 0.065), (783.99, 0.130)]  # C5, E5, G5
    for idx, (freq, onset) in enumerate(notes):
        tone = marimba_note(freq, duration_s=0.28, decay=9.5, bright=0.20)
        tap = wood_click(0.040, base_hz=900.0 + idx * 120.0, decay=80.0, noise_amt=0.18, seed=500 + idx)
        mix_at(buf, tone, onset, gain=0.82)
        mix_at(buf, tap, onset, gain=0.22)
    return normalize(apply_fade(buf, 2.0, 16.0), 0.80)


def synth_guard_warn() -> list[float]:
    """Gentle non-harsh double low wooden pulse for 101 işler taş guard."""
    n = int(SAMPLE_RATE * 0.34)
    buf = [0.0] * n
    t1 = marimba_note(329.63, duration_s=0.15, decay=13.0, bright=0.10)  # E4 soft
    t2 = marimba_note(261.63, duration_s=0.19, decay=11.0, bright=0.08)  # C4 soft
    mix_at(buf, t1, 0.00, gain=0.80)
    mix_at(buf, t2, 0.12, gain=0.95)
    return normalize(apply_fade(buf, 4.0, 18.0), 0.74)


def synth_indicator_declare() -> list[float]:
    """Sparkly bell accent for Gösterge declaration."""
    n = int(SAMPLE_RATE * 0.46)
    buf = [0.0] * n
    notes = [(783.99, 0.00, 0.24), (987.77, 0.06, 0.26), (1174.66, 0.12, 0.32)]  # G5, B5, D6
    for freq, onset, dur in notes:
        tone = marimba_note(freq, duration_s=dur, decay=7.5, bright=0.34)
        mix_at(buf, tone, onset, gain=0.75)
    return normalize(apply_fade(buf, 2.0, 20.0), 0.78)


def synth_round_win() -> list[float]:
    """Uplifting celebratory wooden-marimba & warm chime fanfare."""
    n = int(SAMPLE_RATE * 1.12)
    buf = [0.0] * n
    # Warm ascending arpeggio (C5 - E5 - G5 - C6) + gentle resonant chord bloom
    arp = [
        (523.25, 0.00, 0.36, 0.72),
        (659.25, 0.09, 0.36, 0.76),
        (783.99, 0.18, 0.40, 0.80),
        (1046.50, 0.29, 0.76, 0.92),
    ]
    for idx, (freq, onset, dur, gain) in enumerate(arp):
        tone = marimba_note(freq, duration_s=dur, decay=4.6 if idx == 3 else 7.2, bright=0.28)
        mix_at(buf, tone, onset, gain=gain)
    # Soft supporting warm chord at climax
    for freq, gain in [(523.25, 0.42), (659.25, 0.38), (783.99, 0.40), (1318.51, 0.28)]:
        bloom = marimba_note(freq, duration_s=0.72, decay=4.2, bright=0.24)
        mix_at(buf, bloom, 0.31, gain=gain)
    return normalize(apply_fade(buf, 3.0, 40.0), 0.84)


SOUNDS = {
    "tile_select": synth_tile_select,
    "tile_draw": synth_tile_draw,
    "tile_discard": synth_tile_discard,
    "tile_sort": synth_tile_sort,
    "meld_open": synth_meld_open,
    "guard_warn": synth_guard_warn,
    "indicator_declare": synth_indicator_declare,
    "round_win": synth_round_win,
}


def write_wav(path: Path, samples: list[float]) -> None:
    pcm = bytearray()
    for s in samples:
        val = int(round(clamp(s) * 32767.0))
        pcm.extend(struct.pack("<h", val))
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(bytes(pcm))


def encode_ogg(wav_path: Path, ogg_path: Path) -> None:
    oggenc = shutil.which("oggenc")
    ffmpeg = shutil.which("ffmpeg")
    if oggenc:
        subprocess.run(
            [oggenc, "-Q", "-q", "2", "-o", str(ogg_path), str(wav_path)],
            check=True,
        )
    elif ffmpeg:
        subprocess.run(
            [
                ffmpeg,
                "-y",
                "-loglevel",
                "error",
                "-i",
                str(wav_path),
                "-c:a",
                "libvorbis",
                "-q:a",
                "2",
                str(ogg_path),
            ],
            check=True,
        )
    else:
        raise RuntimeError("Neither oggenc nor ffmpeg found in PATH")


def main() -> None:
    AUDIO_DIR.mkdir(parents=True, exist_ok=True)
    total_bytes = 0
    with tempfile.TemporaryDirectory() as tmpdir:
        tmp = Path(tmpdir)
        for name, synth_fn in SOUNDS.items():
            samples = synth_fn()
            wav_path = tmp / f"{name}.wav"
            ogg_path = AUDIO_DIR / f"{name}.ogg"
            write_wav(wav_path, samples)
            encode_ogg(wav_path, ogg_path)
            size = ogg_path.stat().st_size
            total_bytes += size
            print(f"Generated {ogg_path.relative_to(REPO_ROOT)}: {size:,} bytes ({len(samples)/SAMPLE_RATE:.2f}s)")
    print(f"Total audio size: {total_bytes:,} bytes ({total_bytes / 1024.0:.1f} KB)")


if __name__ == "__main__":
    main()
