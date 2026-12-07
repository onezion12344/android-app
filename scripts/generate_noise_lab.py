#!/usr/bin/env python3
"""
Generate the bundled "Noise Lab" and "Focus" content packs for the Noice Free fork.

License / provenance
--------------------
Every audio file produced by this script is an original work synthesized from
seeded noise and oscillators.  The generated files are dedicated to the public
domain under CC0-1.0 <https://creativecommons.org/publicdomain/zero/1.0/> and
the bundled manifest records that as their source license.  No third-party
samples are used.

The focus tracks use a pad / arpeggio / texture architecture with slow
modulation and modal chord progressions, inspired by the MIT-licensed
focusmusic project.  The code and the audio here are original; only the
general layering idea is borrowed.

Determinism
-----------
Each track uses a fixed numpy PCG64 seed, so the audio is reproducible for a
given numpy + ffmpeg/libmp3lame version.  The manifest `updatedAt` defaults to
the wall clock (use --updated-at to pin it); everything else is deterministic.

Outputs
-------
For every sound, two 128 kbps / 44.1 kHz / stereo MP3 files are written:

    assets/library/segments/<sound>/<sound>/128k.mp3
        The long segment listed in the manifest.

    assets/library/segments/<sound>/<sound>_<sound>/128k.mp3
        The implicit "bridge" segment that the player creates for contiguous
        sounds (maxSilence = 0).  The app queues the bridge after the main
        segment and then returns to the main segment, so both files are
        required for offline playback.

The main segments are crossfaded at their loop boundary.  The bridges are
derived from the start and end of the main loop so that main -> bridge and
bridge -> main transitions are sample-continuous.

Usage
-----
    python3 scripts/generate_noise_lab.py                  # fill in missing audio, update manifests, verify
    python3 scripts/generate_noise_lab.py --force          # regenerate all audio
    python3 scripts/generate_noise_lab.py --verify-only    # verify existing assets only
    python3 scripts/generate_noise_lab.py --only green_noise,focus_flow_1 --force

Dependencies: Python 3.8+, numpy, ffmpeg/ffprobe with libmp3lame.
"""

from __future__ import annotations

import argparse
import json
import math
import re
import subprocess
import sys
import tempfile
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Callable, Dict, List, Optional, Sequence, Tuple
from urllib.parse import quote, unquote

import numpy as np

# ---------------------------------------------------------------------------
# Global audio constants
# ---------------------------------------------------------------------------

SAMPLE_RATE = 44100
CHANNELS = 2
BITRATE = "128k"
BITRATE_BPS = 128_000
TARGET_LUFS = -20.0
PEAK_CEILING_DB = -1.0       # true-peak ceiling, dBTP
PRE_ENCODE_PEAK_DB = -1.5    # leave a little headroom before loudness gain
WARMUP_SECONDS = 2.0         # discarded on each side to hide WOLA edge effects

NOISE_DURATION = 300.0       # 5 minutes
NOISE_CROSSFADE = 5.0
NOISE_BRIDGE = 8.0
NOISE_BRIDGE_CROSSFADE = 4.0

FOCUS_DURATION = 600.0       # 10 minutes
FOCUS_CROSSFADE = 8.0
FOCUS_BRIDGE = 15.0
FOCUS_BRIDGE_CROSSFADE = 8.0

VELVET_DENSITY = 0.05        # expected impulses per sample (~2205 per second)

# LFO rates are integer multiples of 1 / FOCUS_DURATION so that the slow
# modulation is periodic over the loop length.
FOCUS_LFO_RATES = np.array([1, 2, 3, 4, 5, 6], dtype=np.float64) / FOCUS_DURATION

# ---------------------------------------------------------------------------
# Icons
# ---------------------------------------------------------------------------

ICON_GREEN = (
    '<path d="M7 32h7l4-11 5 22 6-17 5 12 5-8 5 6 5-4h8" fill="none" '
    'stroke="#fff" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/>'
)
ICON_BLUE = (
    '<path d="M7 42l8-3 8-5 8-8 8-6 8-4 8-3" fill="none" stroke="#fff" '
    'stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/>'
    '<path d="M7 26l8 3 8 5 8 8 8 6 8 4 8 3" fill="none" stroke="#fff" '
    'stroke-width="1.6" opacity=".55" stroke-linecap="round" stroke-linejoin="round"/>'
)
ICON_VIOLET = (
    '<path d="M7 34l4-14 4 24 4-20 4 16 4-22 4 24 4-18 4 12 4-8 4 4h5" '
    'fill="none" stroke="#fff" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/>'
)
ICON_GREY = (
    '<path d="M7 32c4-12 8-12 12 0s8 12 12 0 8-12 12 0 8 12 12 0" fill="none" '
    'stroke="#fff" stroke-width="3.2" stroke-linecap="round"/>'
)
ICON_VELVET = (
    '<path d="M7 32h6l2-14 2 28 2-20 2 14 2-24 2 26 2-16 2 10 2-6h6" fill="none" '
    'stroke="#fff" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>'
    '<circle cx="16" cy="46" r="2" fill="#fff" opacity=".7"/>'
    '<circle cx="48" cy="18" r="2" fill="#fff" opacity=".7"/>'
)
ICON_FOCUS_1 = (
    '<path d="M8 40c7-18 15-18 24 0s17 18 24 0" fill="none" stroke="#fff" '
    'stroke-width="3.2" stroke-linecap="round"/>'
    '<circle cx="20" cy="24" r="3" fill="#fff" opacity=".8"/>'
    '<circle cx="44" cy="24" r="3" fill="#fff" opacity=".8"/>'
)
ICON_FOCUS_2 = (
    '<path d="M8 36c8-12 14-12 24 0s16 12 24 0" fill="none" stroke="#fff" '
    'stroke-width="3" stroke-linecap="round"/>'
    '<path d="M8 46c8-8 14-8 24 0s16 8 24 0" fill="none" stroke="#fff" '
    'stroke-width="1.8" opacity=".55" stroke-linecap="round"/>'
)


def make_icon(color: str, markup: str) -> str:
    """Return a percent-encoded SVG data URI, matching the bundled manifest style."""
    svg = (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">'
        f'<rect width="64" height="64" rx="14" fill="{color}"/>'
        f"{markup}"
        "</svg>"
    )
    return "data:image/svg+xml," + quote(svg, safe="/:")


# ---------------------------------------------------------------------------
# Sound specifications
# ---------------------------------------------------------------------------

@dataclass(frozen=True)
class SoundSpec:
    id: str
    group_id: str
    name: str
    tags: Tuple[str, ...]
    color: str
    icon_markup: str
    kind: str                     # "noise" or "focus"
    seed: int
    noise_profile: str = ""       # green / blue / violet / grey / velvet
    # focus-only parameters
    bpm: float = 0.0
    chord_duration: float = 0.0
    progression: Tuple[str, ...] = ()
    offset: float = 0.0
    arp_lo: int = 0
    arp_hi: int = 127
    arp_decay: float = 2.5
    pad_cutoff: float = 1800.0
    pad_level: float = 0.115
    arp_level: float = 0.050
    texture_level: float = 0.030
    texture_cutoff: float = 9000.0
    energy_ramp: Tuple[float, float, float] = (0.0, 0.0, 0.0)

    @property
    def icon(self) -> str:
        return make_icon(self.color, self.icon_markup)


SOUND_SPECS: Tuple[SoundSpec, ...] = (
    # --- Noise Lab ---------------------------------------------------------
    SoundSpec(
        id="green_noise", group_id="noise_lab", name="Green Noise",
        tags=("static", "focus"), color="#1B5E20", icon_markup=ICON_GREEN,
        kind="noise", seed=1101, noise_profile="green",
    ),
    SoundSpec(
        id="blue_noise", group_id="noise_lab", name="Blue Noise",
        tags=("static", "focus"), color="#0D47A1", icon_markup=ICON_BLUE,
        kind="noise", seed=1102, noise_profile="blue",
    ),
    SoundSpec(
        id="violet_noise", group_id="noise_lab", name="Violet Noise",
        tags=("static", "focus"), color="#4A148C", icon_markup=ICON_VIOLET,
        kind="noise", seed=1103, noise_profile="violet",
    ),
    SoundSpec(
        id="grey_noise", group_id="noise_lab", name="Grey Noise",
        tags=("static", "focus"), color="#37474F", icon_markup=ICON_GREY,
        kind="noise", seed=1104, noise_profile="grey",
    ),
    SoundSpec(
        id="velvet_noise", group_id="noise_lab", name="Velvet Noise",
        tags=("static", "focus"), color="#880E4F", icon_markup=ICON_VELVET,
        kind="noise", seed=1105, noise_profile="velvet",
    ),
    # --- Focus -------------------------------------------------------------
    # D Dorian, 72 BPM, i - IV - v - VII.  The 30 s chord grid starts at
    # -15 s so the loop begins and ends in the middle of a Dm7 sustain.
    SoundSpec(
        id="focus_flow_1", group_id="focus_lab", name="Focus Flow 1",
        tags=("focus", "music"), color="#00695C", icon_markup=ICON_FOCUS_1,
        kind="focus", seed=2001, bpm=72.0, chord_duration=30.0,
        progression=("Dm7", "G", "Am7", "C"), offset=15.0,
        arp_lo=62, arp_hi=81, arp_decay=2.5, pad_cutoff=1800.0,
        pad_level=0.115, arp_level=0.050, texture_level=0.030,
        texture_cutoff=9000.0, energy_ramp=(90.0, 480.0, 60.0),
    ),
    # A Aeolian, 66 BPM, i - VI - III - VII - v.  The 40 s grid starts at
    # -20 s; sixteen events cover the ten minutes and start/end on Am7.
    SoundSpec(
        id="focus_flow_2", group_id="focus_lab", name="Focus Flow 2",
        tags=("focus", "music"), color="#E65100", icon_markup=ICON_FOCUS_2,
        kind="focus", seed=2002, bpm=66.0, chord_duration=40.0,
        progression=("Am7", "Fmaj7", "Cmaj7", "G6", "Em7"), offset=20.0,
        arp_lo=57, arp_hi=76, arp_decay=3.5, pad_cutoff=1200.0,
        pad_level=0.115, arp_level=0.050, texture_level=0.032,
        texture_cutoff=8000.0, energy_ramp=(120.0, 480.0, 60.0),
    ),
)

GROUPS: Tuple[Tuple[str, str], ...] = (
    ("focus_lab", "Focus"),
    ("noise_lab", "Noise Lab"),
)

TAGS: Tuple[Tuple[str, str], ...] = (
    ("focus", "Focus"),
    ("music", "Music"),
)

SOURCE = {
    "name": "Generated for this fork",
    "url": "",
    "license": "CC0-1.0",
    "author": {"name": "Noice Free contributors", "url": ""},
}

# ---------------------------------------------------------------------------
# Small numerical helpers
# ---------------------------------------------------------------------------


def db_to_lin(db: float) -> float:
    return 10.0 ** (db / 20.0)


def lin_to_db(x: float) -> float:
    return 20.0 * math.log10(max(x, 1e-12))


def sine_window(n: int) -> np.ndarray:
    """Periodic sine window.  Sum of w^2 over 50% overlap is exactly 1."""
    return np.sin(np.pi * (np.arange(n) + 0.5) / n).astype(np.float32)


def peak_abs(x: np.ndarray, chunk: int = 1 << 20) -> float:
    """Peak absolute value, computed in chunks to avoid a large temporary."""
    m = 0.0
    for start in range(0, len(x), chunk):
        m = max(m, float(np.abs(x[start:start + chunk]).max()))
    return m


def rms(x: np.ndarray, chunk: int = 1 << 20) -> float:
    """RMS, accumulated in float64 over chunks."""
    total = 0.0
    for start in range(0, len(x), chunk):
        seg = x[start:start + chunk].astype(np.float64)
        total += float(np.sum(seg * seg))
    return math.sqrt(total / max(x.size, 1))


def scale_in_place(x: np.ndarray, target_rms: float) -> None:
    x *= target_rms / max(rms(x), 1e-9)


def normalize_peak(x: np.ndarray, peak_db: float) -> np.ndarray:
    p = peak_abs(x)
    if p > 0:
        x *= db_to_lin(peak_db) / p
    return x


# ---------------------------------------------------------------------------
# Spectral shaping
# ---------------------------------------------------------------------------

def _hp(f: np.ndarray, fc: float, order: int) -> np.ndarray:
    r = (f / fc) ** (2 * order)
    return np.sqrt(r / (1.0 + r))


def _lp(f: np.ndarray, fc: float, order: int) -> np.ndarray:
    return 1.0 / np.sqrt(1.0 + (f / fc) ** (2 * order))


def _a_weighting_db(f: np.ndarray) -> np.ndarray:
    """A-weighting transfer function in dB (0 dB at 1 kHz)."""
    f = np.asarray(f, dtype=np.float64)
    f2 = f * f
    ra = (12194.0 ** 2 * f2 ** 2) / (
        (f2 + 20.6 ** 2)
        * np.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2))
        * (f2 + 12194.0 ** 2)
    )
    return 20.0 * np.log10(np.maximum(ra, 1e-30)) + 2.0


def magnitude_fn(profile: str, texture_cutoff: float = 9000.0) -> Callable[[np.ndarray], np.ndarray]:
    """Return a magnitude-response function for the given noise profile."""

    def green(f: np.ndarray) -> np.ndarray:
        # Smooth band-pass centred on 500 Hz; -24 dB at one octave away.
        g = -24.0 * np.log2(np.maximum(f, 1e-6) / 500.0) ** 2
        return 10.0 ** (g / 20.0)

    def blue(f: np.ndarray) -> np.ndarray:
        # +3 dB/octave, with sub-sonic and ultrasonic guards.
        g = np.clip(3.0 * np.log2(np.maximum(f, 1e-6) / 1000.0), -60.0, 60.0)
        return 10.0 ** (g / 20.0) * _hp(f, 20.0, 4) * _lp(f, 20000.0, 8)

    def violet(f: np.ndarray) -> np.ndarray:
        # +6 dB/octave, with sub-sonic and ultrasonic guards.
        g = np.clip(6.0 * np.log2(np.maximum(f, 1e-6) / 1000.0), -60.0, 60.0)
        return 10.0 ** (g / 20.0) * _hp(f, 20.0, 4) * _lp(f, 20000.0, 8)

    def grey(f: np.ndarray) -> np.ndarray:
        # Inverse A-weighting.  The low-frequency boost is clamped to +24 dB
        # so the track remains listenable and does not spend all of its
        # headroom on sub-bass.
        g = np.minimum(-_a_weighting_db(np.maximum(f, 1e-6)), 24.0)
        return 10.0 ** (g / 20.0) * _hp(f, 20.0, 4) * _lp(f, 20000.0, 8)

    def velvet(f: np.ndarray) -> np.ndarray:
        # Sparse impulses already have a flat spectrum; gently band-limit
        # them so they sound velvety rather than like raw white noise.
        return _hp(f, 50.0, 4) * _lp(f, 12000.0, 4)

    def pink(f: np.ndarray) -> np.ndarray:
        # -3 dB/octave bed for the focus tracks.
        g = np.clip(-3.0 * np.log2(np.maximum(f, 1e-6) / 1000.0), -30.0, 30.0)
        return 10.0 ** (g / 20.0) * _hp(f, 30.0, 4) * _lp(f, texture_cutoff, 6)

    fns = {
        "green": green,
        "blue": blue,
        "violet": violet,
        "grey": grey,
        "velvet": velvet,
        "pink": pink,
    }
    return fns[profile]


def spectral_filter(
    x: np.ndarray,
    mag_fn: Callable[[np.ndarray], np.ndarray],
    block: int = 16384,
) -> np.ndarray:
    """
    Zero-phase magnitude filtering using weighted overlap-add.

    A sine analysis/synthesis window with 50% overlap reconstructs a
    passthrough signal exactly (sum of w^2 == 1), and the smooth magnitude
    curves used here are short enough to avoid significant time aliasing.
    """
    if x.ndim == 1:
        x = x[:, None]
        squeeze = True
    else:
        squeeze = False

    n, channels = x.shape
    hop = block // 2
    window = sine_window(block)
    freqs = np.fft.rfftfreq(block, 1.0 / SAMPLE_RATE)
    mag = mag_fn(freqs).astype(np.float32)

    y = np.zeros((n + block, channels), dtype=np.float32)
    for start in range(0, n, hop):
        seg = x[start:start + block]
        if len(seg) < block:
            seg = np.pad(seg, ((0, block - len(seg)), (0, 0)))
        spec = np.fft.rfft(seg * window[:, None], axis=0)
        spec *= mag[:, None]
        out = np.fft.irfft(spec, block, axis=0).astype(np.float32) * window[:, None]
        y[start:start + block] += out

    y = y[:n]
    return y[:, 0] if squeeze else y


# ---------------------------------------------------------------------------
# Loop construction
# ---------------------------------------------------------------------------


def make_loop(x: np.ndarray, duration_s: float, crossfade_s: float) -> np.ndarray:
    """
    Build a click-free loop of `duration_s` seconds from a longer signal.

    The output starts at x[C] and ends just before x[C], because the last C
    samples are an equal-power crossfade between the tail x[T:T+C] and the
    head x[0:C].  At the wrap point the last output sample approaches
    x[C-1], which is adjacent to the first output sample x[C].
    """
    total = int(round(duration_s * SAMPLE_RATE))
    fade = int(round(crossfade_s * SAMPLE_RATE))
    if len(x) < total + fade:
        raise ValueError("input is shorter than duration + crossfade")

    y = x[fade:fade + total].copy()
    theta = np.linspace(0.0, np.pi / 2.0, fade, endpoint=False, dtype=np.float32)
    y[-fade:] = (
        x[total:total + fade] * np.cos(theta)[:, None]
        + x[:fade] * np.sin(theta)[:, None]
    )
    return y


def make_bridge(y: np.ndarray, bridge_s: float, crossfade_s: float) -> np.ndarray:
    """
    Build the implicit bridge segment for a single-segment contiguous sound.

    The player queues the bridge after the main segment and then returns to
    the main segment.  The bridge therefore starts at y[0] (matching the main
    loop's start) and its last C samples crossfade into the main loop's last
    C samples, so the bridge's end matches the main loop's end.
    """
    bridge = int(round(bridge_s * SAMPLE_RATE))
    fade = int(round(crossfade_s * SAMPLE_RATE))
    total = len(y)
    if bridge <= fade or total < bridge:
        raise ValueError("invalid bridge length")

    z = y[:bridge].copy()
    theta = np.linspace(0.0, np.pi / 2.0, fade, endpoint=False, dtype=np.float32)
    z[-fade:] = (
        y[bridge - fade:bridge] * np.cos(theta)[:, None]
        + y[total - fade:total] * np.sin(theta)[:, None]
    )
    return z


# ---------------------------------------------------------------------------
# Noise Lab synthesis
# ---------------------------------------------------------------------------


def generate_velvet_source(rng: np.random.Generator, n: int) -> np.ndarray:
    """Sparse +-1 impulses at the requested expected density."""
    mask = rng.random((n, CHANNELS), dtype=np.float32) < VELVET_DENSITY
    signs = (
        rng.integers(0, 2, size=(n, CHANNELS), dtype=np.int8).astype(np.float32) * 2.0 - 1.0
    )
    return mask.astype(np.float32) * signs


def generate_noise(spec: SoundSpec) -> np.ndarray:
    total = NOISE_DURATION + NOISE_CROSSFADE
    warm = int(round(WARMUP_SECONDS * SAMPLE_RATE))
    n = int(round((WARMUP_SECONDS + total + WARMUP_SECONDS) * SAMPLE_RATE))
    rng = np.random.default_rng(spec.seed)

    if spec.noise_profile == "velvet":
        x = generate_velvet_source(rng, n)
    else:
        x = rng.standard_normal((n, CHANNELS), dtype=np.float32)

    x = spectral_filter(x, magnitude_fn(spec.noise_profile))
    # Discard the filter's edge transients.
    x = x[warm:warm + int(round(total * SAMPLE_RATE))]
    return make_loop(x, NOISE_DURATION, NOISE_CROSSFADE)


# ---------------------------------------------------------------------------
# Focus synthesis
# ---------------------------------------------------------------------------

# Pad voicings.  The low note anchors each chord; the upper notes are voiced
# close together so chord changes move smoothly.
CHORDS: Dict[str, List[int]] = {
    "Dm7": [38, 50, 53, 57, 60],
    "G": [43, 50, 55, 59],
    "Am7": [45, 52, 57, 60],
    "C": [48, 55, 60, 64],
    "Fmaj7": [41, 48, 53, 57, 64],
    "Cmaj7": [48, 55, 59, 64],
    "G6": [43, 50, 55, 59, 64],
    "Em7": [40, 47, 52, 55, 62],
}

# Arpeggio chord tones in the upper register.
ARP_TONES: Dict[str, List[int]] = {
    "Dm7": [62, 65, 69, 72],
    "G": [67, 71, 74, 79],
    "Am7": [69, 72, 76, 79],
    "C": [72, 76, 79, 84],
    "Fmaj7": [65, 69, 72, 76],
    "Cmaj7": [60, 64, 67, 71],
    "G6": [67, 71, 74, 76],
    "Em7": [64, 67, 71, 74],
}


def midi_hz(midi: int) -> float:
    return 440.0 * 2.0 ** ((midi - 69) / 12.0)


def _asr_envelope(n: int, attack_s: float, release_s: float) -> np.ndarray:
    a = min(int(attack_s * SAMPLE_RATE), n // 2)
    r = min(int(release_s * SAMPLE_RATE), n - a)
    env = np.ones(n, dtype=np.float32)
    if a > 0:
        env[:a] = 0.5 - 0.5 * np.cos(np.pi * np.arange(a) / a)
    if r > 0:
        env[n - r:] = 0.5 + 0.5 * np.cos(np.pi * np.arange(r) / r)
    return env


def add_pad_note(
    buf: np.ndarray,
    start: int,
    duration_s: float,
    midi: int,
    gain: float,
    rng: np.random.Generator,
    cutoff: float,
    lfo_rates: np.ndarray,
) -> None:
    """
    Add one soft, detuned pad note.

    `start` may be negative: notes are rendered on their own timeline and the
    part before the buffer start is discarded.  This is what keeps the loop's
    first sample in the middle of a sustained tonic chord rather than at a
    fresh attack.
    """
    n_total = int(round(duration_s * SAMPLE_RATE))
    t = np.arange(n_total, dtype=np.float32) / SAMPLE_RATE
    env = _asr_envelope(n_total, 6.0, 6.0)
    f0 = midi_hz(midi)

    # Two detuned groups, panned to opposite sides and slowly drifting.
    for group, detune in enumerate((-5.0, 5.0)):
        f_det = f0 * 2.0 ** (detune / 1200.0)
        rate = float(lfo_rates[rng.integers(0, len(lfo_rates))])
        phase = float(rng.uniform(0.0, 2.0 * np.pi))
        amp_lfo = (1.0 + 0.22 * np.sin(2.0 * np.pi * rate * t + phase)).astype(np.float32)

        mono = np.zeros(n_total, dtype=np.float32)
        for harmonic in range(1, 6):
            fh = harmonic * f_det
            if fh > 9000.0:
                continue
            amp = gain * (1.0 / harmonic ** 1.6) / math.sqrt(1.0 + (fh / cutoff) ** 4)
            osc_phase = float(rng.uniform(0.0, 2.0 * np.pi))
            mono += np.sin(2.0 * np.pi * fh * t + osc_phase).astype(np.float32) * (amp_lfo * amp)

        mono *= env

        pan_rate = float(lfo_rates[rng.integers(0, len(lfo_rates))])
        pan_phase = float(rng.uniform(0.0, 2.0 * np.pi))
        base = 0.35 if group == 0 else 0.65
        pan = (base + 0.16 * np.sin(2.0 * np.pi * pan_rate * t + pan_phase)).astype(np.float32)
        gl = np.cos(pan * np.pi / 2.0)
        gr = np.sin(pan * np.pi / 2.0)

        s0 = start
        if s0 < 0:
            skip = -s0
            if skip >= n_total:
                continue
            mono = mono[skip:]
            gl = gl[skip:]
            gr = gr[skip:]
            s0 = 0

        available = min(len(mono), len(buf) - s0)
        if available <= 0:
            continue
        buf[s0:s0 + available, 0] += mono[:available] * gl[:available]
        buf[s0:s0 + available, 1] += mono[:available] * gr[:available]


def add_arp_note(
    buf: np.ndarray,
    start: int,
    midi: int,
    velocity: float,
    decay_s: float,
    pan: float,
    echo_delay_s: float,
) -> None:
    """Add one plucked arpeggio note with two tempo-locked echoes."""
    duration_s = min(decay_s * 5.0, 12.0)
    n = int(round(duration_s * SAMPLE_RATE))
    if start >= len(buf):
        return
    n = min(n, len(buf) - start)
    if n <= 0:
        return

    t = np.arange(n, dtype=np.float32) / SAMPLE_RATE
    env = np.exp(-t / decay_s).astype(np.float32)
    attack = int(0.008 * SAMPLE_RATE)
    env[:attack] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(attack) / attack)
    # Short fade-out so a truncated tail cannot click.
    tail = min(int(0.02 * SAMPLE_RATE), n)
    env[-tail:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(tail) / tail)

    f = midi_hz(midi)
    sig = (
        np.sin(2.0 * np.pi * f * t)
        + 0.28 * np.sin(4.0 * np.pi * f * t)
        + 0.10 * np.sin(6.0 * np.pi * f * t)
    ).astype(np.float32)
    sig *= env * velocity

    gl, gr = math.cos(pan * math.pi / 2.0), math.sin(pan * math.pi / 2.0)
    buf[start:start + n, 0] += sig * gl
    buf[start:start + n, 1] += sig * gr

    for delay_s, echo_gain, pan_shift in ((echo_delay_s, 0.28, 0.35), (2.0 * echo_delay_s, 0.09, -0.30)):
        echo_start = start + int(round(delay_s * SAMPLE_RATE))
        if echo_start >= len(buf):
            break
        echo_n = min(n, len(buf) - echo_start)
        echo_pan = float(np.clip(pan + pan_shift, 0.0, 1.0))
        el, er = math.cos(echo_pan * math.pi / 2.0), math.sin(echo_pan * math.pi / 2.0)
        buf[echo_start:echo_start + echo_n, 0] += sig[:echo_n] * echo_gain * el
        buf[echo_start:echo_start + echo_n, 1] += sig[:echo_n] * echo_gain * er


def generate_focus(spec: SoundSpec) -> np.ndarray:
    total = FOCUS_DURATION + FOCUS_CROSSFADE
    n = int(round(total * SAMPLE_RATE))
    pad = np.zeros((n, CHANNELS), dtype=np.float32)
    arp = np.zeros((n, CHANNELS), dtype=np.float32)
    rng = np.random.default_rng(spec.seed)

    # ---- pad ------------------------------------------------------------
    events: List[Tuple[float, str]] = []
    k = 0
    event_time = -spec.offset
    while event_time < total:
        events.append((event_time, spec.progression[k % len(spec.progression)]))
        event_time += spec.chord_duration
        k += 1

    for event_time, chord in events:
        notes = CHORDS[chord]
        gain = 0.075 / math.sqrt(len(notes))
        # Very slow filter movement across the chord grid.
        cutoff = spec.pad_cutoff * (
            0.78 + 0.22 * math.sin(2.0 * math.pi * (2.0 / FOCUS_DURATION) * event_time + 0.7)
        )
        for midi in notes:
            add_pad_note(
                pad, int(round(event_time * SAMPLE_RATE)), spec.chord_duration + 12.0,
                midi, gain, rng, cutoff, FOCUS_LFO_RATES,
            )

    # ---- arpeggio -------------------------------------------------------
    beat = 60.0 / spec.bpm
    step = beat / 2.0
    pattern = {0, 2, 3, 5, 6, 8, 10, 11, 13, 14}  # 16 steps = 2 bars
    echo_delay = 0.75 * beat
    previous_degree: Optional[int] = None
    steps = int(total / step)
    for step_index in range(steps):
        t = step_index * step
        if step_index % 16 not in pattern:
            continue

        chord_index = int(math.floor((t + spec.offset) / spec.chord_duration))
        chord = spec.progression[chord_index % len(spec.progression)]
        tones = [m for m in ARP_TONES[chord] if spec.arp_lo <= m <= spec.arp_hi]
        if not tones:
            continue

        if previous_degree is None:
            degree = 0
        else:
            move = int(rng.integers(-1, 2))
            if rng.random() < 0.12:
                move = int(rng.integers(-2, 3))
            degree = int(np.clip(previous_degree + move, 0, len(tones) - 1))
        previous_degree = degree
        midi = tones[degree]

        # Energy envelope: fade in, sustain, fade out well before the loop end.
        ramp_in, ramp_out_start, ramp_out_length = spec.energy_ramp
        if t < ramp_in:
            energy = t / ramp_in if ramp_in > 0 else 1.0
        elif t > ramp_out_start:
            energy = max(0.0, 1.0 - (t - ramp_out_start) / ramp_out_length)
        else:
            energy = 1.0

        if energy <= 0.04:
            continue
        if rng.random() > 0.90 * energy:
            continue

        velocity = float(np.clip(0.38 * energy * rng.uniform(0.70, 1.0), 0.0, 1.0))
        pan = 0.5 + 0.28 * math.sin(2.0 * math.pi * (3.0 / FOCUS_DURATION) * t + 1.0)
        add_arp_note(
            arp, int(round(t * SAMPLE_RATE)), midi, velocity, spec.arp_decay,
            pan, echo_delay,
        )

    # ---- texture --------------------------------------------------------
    warm = int(round(WARMUP_SECONDS * SAMPLE_RATE))
    texture_n = int(round((total + 2.0 * WARMUP_SECONDS) * SAMPLE_RATE))
    white = rng.standard_normal((texture_n, CHANNELS), dtype=np.float32)
    texture_full = spectral_filter(white, magnitude_fn("pink", spec.texture_cutoff))
    del white
    texture = texture_full[warm:warm + n]
    del texture_full

    tt = np.arange(n, dtype=np.float32) / SAMPLE_RATE
    texture[:, 0] *= (
        0.70 + 0.30 * np.sin(2.0 * np.pi * (1.0 / FOCUS_DURATION) * tt)
    ).astype(np.float32)
    texture[:, 1] *= (
        0.70 + 0.30 * np.sin(2.0 * np.pi * (2.0 / FOCUS_DURATION) * tt + 1.3)
    ).astype(np.float32)

    # ---- mix ------------------------------------------------------------
    scale_in_place(pad, spec.pad_level)
    scale_in_place(arp, spec.arp_level)
    scale_in_place(texture, spec.texture_level)
    pad += arp
    pad += texture
    mix = pad
    del arp, texture

    return make_loop(mix, FOCUS_DURATION, FOCUS_CROSSFADE)


# ---------------------------------------------------------------------------
# Encoding / measurement
# ---------------------------------------------------------------------------


def write_raw(path: Path, x: np.ndarray) -> None:
    np.ascontiguousarray(x, dtype="<f4").tofile(path)


def encode_mp3(raw_path: Path, mp3_path: Path) -> None:
    mp3_path.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        "ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
        "-f", "f32le", "-ar", str(SAMPLE_RATE), "-ac", str(CHANNELS),
        "-i", str(raw_path),
        "-c:a", "libmp3lame", "-b:a", BITRATE,
        "-ar", str(SAMPLE_RATE), "-ac", str(CHANNELS),
        "-write_xing", "1", "-id3v2_version", "0", "-map_metadata", "-1",
        str(mp3_path),
    ]
    subprocess.run(cmd, check=True)


def measure_loudness(path: Path, raw: bool = False) -> Tuple[float, float]:
    """Return (integrated LUFS, true peak dBTP) using ffmpeg's ebur128."""
    cmd = ["ffmpeg", "-hide_banner", "-nostats"]
    if raw:
        cmd += ["-f", "f32le", "-ar", str(SAMPLE_RATE), "-ac", str(CHANNELS)]
    cmd += ["-i", str(path), "-af", "ebur128=peak=true", "-f", "null", "-"]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    text = proc.stderr
    # ebur128 prints a per-frame `I:` line and then a final summary; take the
    # last match so we use the integrated summary, not the first frame.
    lufs_matches = re.findall(r"I:\s+(-?[\d.]+)\s+LUFS", text)
    peak_matches = re.findall(r"Peak:\s+(-?[\d.]+)\s+dBFS", text)
    if not lufs_matches or not peak_matches:
        raise RuntimeError(f"could not parse ebur128 output for {path}:\n{text[-2000:]}")
    return float(lufs_matches[-1]), float(peak_matches[-1])


def ffprobe_file(path: Path) -> Dict[str, object]:
    cmd = [
        "ffprobe", "-v", "error", "-select_streams", "a:0",
        "-show_entries", "stream=codec_name,sample_rate,channels,bit_rate,duration",
        "-show_entries", "format=duration,bit_rate,size",
        "-of", "json", str(path),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True, check=True)
    data = json.loads(proc.stdout)
    stream = data["streams"][0]
    fmt = data["format"]
    return {
        "codec_name": stream.get("codec_name"),
        "sample_rate": int(stream.get("sample_rate", 0)),
        "channels": int(stream.get("channels", 0)),
        "stream_bit_rate": int(stream.get("bit_rate", 0) or 0),
        "stream_duration": float(stream.get("duration", 0.0) or 0.0),
        "format_duration": float(fmt.get("duration", 0.0) or 0.0),
        "format_bit_rate": int(fmt.get("bit_rate", 0) or 0),
        "size": int(fmt.get("size", 0) or 0),
    }


def decode_mp3(path: Path) -> np.ndarray:
    cmd = [
        "ffmpeg", "-v", "error", "-i", str(path),
        "-f", "f32le", "-acodec", "pcm_f32le",
        "-ar", str(SAMPLE_RATE), "-ac", str(CHANNELS), "-",
    ]
    proc = subprocess.run(cmd, capture_output=True, check=True)
    data = np.frombuffer(proc.stdout, dtype="<f4")
    if data.size % CHANNELS != 0:
        raise RuntimeError(f"decoded sample count is not a multiple of {CHANNELS}")
    return data.reshape(-1, CHANNELS)


# ---------------------------------------------------------------------------
# Rendering
# ---------------------------------------------------------------------------


def asset_paths(assets_dir: Path, spec: SoundSpec) -> Tuple[Path, Path]:
    segment_dir = assets_dir / "segments" / spec.id / spec.id
    bridge_dir = assets_dir / "segments" / spec.id / f"{spec.id}_{spec.id}"
    return segment_dir / "128k.mp3", bridge_dir / "128k.mp3"


def render_sound(spec: SoundSpec, assets_dir: Path, force: bool) -> Dict[str, object]:
    main_mp3, bridge_mp3 = asset_paths(assets_dir, spec)
    if main_mp3.exists() and bridge_mp3.exists() and not force:
        print(f"[{spec.id}] audio exists, skipping generation")
        return {"skipped": True}

    print(f"[{spec.id}] synthesizing {spec.kind} ...", flush=True)
    started = time.time()
    if spec.kind == "noise":
        y = generate_noise(spec)
        bridge_seconds, bridge_crossfade = NOISE_BRIDGE, NOISE_BRIDGE_CROSSFADE
    elif spec.kind == "focus":
        y = generate_focus(spec)
        bridge_seconds, bridge_crossfade = FOCUS_BRIDGE, FOCUS_BRIDGE_CROSSFADE
    else:
        raise ValueError(f"unknown sound kind: {spec.kind}")

    expected_duration = NOISE_DURATION if spec.kind == "noise" else FOCUS_DURATION
    if len(y) != int(round(expected_duration * SAMPLE_RATE)):
        raise RuntimeError(f"[{spec.id}] unexpected length {len(y)}")

    normalize_peak(y, PRE_ENCODE_PEAK_DB)
    print(f"[{spec.id}] synthesized in {time.time() - started:.1f}s", flush=True)

    with tempfile.TemporaryDirectory(prefix=f"noise-lab-{spec.id}-") as tmp:
        raw_path = Path(tmp) / "main.raw"

        write_raw(raw_path, y)
        raw_lufs, raw_true_peak = measure_loudness(raw_path, raw=True)
        gain_db = TARGET_LUFS - raw_lufs
        max_gain_db = PEAK_CEILING_DB - raw_true_peak
        if gain_db > max_gain_db:
            print(
                f"[{spec.id}] peak-limited: wanted {gain_db:+.2f} dB, "
                f"using {max_gain_db:+.2f} dB to keep true peak <= {PEAK_CEILING_DB} dBTP"
            )
            gain_db = max_gain_db
        y *= db_to_lin(gain_db)

        write_raw(raw_path, y)
        main_mp3.parent.mkdir(parents=True, exist_ok=True)
        encode_mp3(raw_path, main_mp3)

        # One correction pass if the encoder shifted the loudness noticeably.
        mp3_lufs, mp3_true_peak = measure_loudness(main_mp3)
        if abs(mp3_lufs - TARGET_LUFS) > 0.3:
            correction = TARGET_LUFS - mp3_lufs
            if mp3_true_peak + correction <= PEAK_CEILING_DB:
                print(f"[{spec.id}] loudness correction {correction:+.2f} dB")
                y *= db_to_lin(correction)
                write_raw(raw_path, y)
                encode_mp3(raw_path, main_mp3)
                mp3_lufs, mp3_true_peak = measure_loudness(main_mp3)

        # Bridge: derived from the final, gain-adjusted main loop.
        bridge = make_bridge(y, bridge_seconds, bridge_crossfade)
        write_raw(raw_path, bridge)
        bridge_mp3.parent.mkdir(parents=True, exist_ok=True)
        encode_mp3(raw_path, bridge_mp3)
        bridge_lufs, bridge_true_peak = measure_loudness(bridge_mp3)

    print(
        f"[{spec.id}] main: {expected_duration:.1f}s, {main_mp3.stat().st_size / 1e6:.2f} MB, "
        f"{mp3_lufs:.1f} LUFS, {mp3_true_peak:.1f} dBTP; "
        f"bridge: {bridge_seconds:.0f}s, {bridge_mp3.stat().st_size / 1e3:.0f} KB, "
        f"{bridge_lufs:.1f} LUFS",
        flush=True,
    )
    return {
        "skipped": False,
        "duration": expected_duration,
        "main_size": main_mp3.stat().st_size,
        "bridge_size": bridge_mp3.stat().st_size,
        "lufs": mp3_lufs,
        "true_peak": mp3_true_peak,
        "bridge_lufs": bridge_lufs,
        "bridge_true_peak": bridge_true_peak,
        "elapsed": time.time() - started,
    }


# ---------------------------------------------------------------------------
# Manifest updates
# ---------------------------------------------------------------------------


def sound_entry(spec: SoundSpec) -> Dict[str, object]:
    return {
        "groupId": spec.group_id,
        "icon": spec.icon,
        "id": spec.id,
        "maxSilence": 0,
        "name": spec.name,
        "segments": [{"isFree": True, "name": spec.id}],
        "sources": [dict(SOURCE)],
        "tags": list(spec.tags),
    }


def update_manifest(path: Path, updated_at: int, preserve_names: bool) -> None:
    manifest = json.loads(path.read_text(encoding="utf-8"))

    groups = manifest.setdefault("groups", [])
    for group_id, group_name in GROUPS:
        existing = next((g for g in groups if g.get("id") == group_id), None)
        if existing is None:
            groups.append({"id": group_id, "name": group_name})
        elif not preserve_names:
            existing["name"] = group_name

    tags = manifest.setdefault("tags", [])
    for tag_id, tag_name in TAGS:
        existing = next((t for t in tags if t.get("id") == tag_id), None)
        if existing is None:
            tags.append({"id": tag_id, "name": tag_name})
        elif not preserve_names:
            existing["name"] = tag_name

    sounds = manifest.setdefault("sounds", [])
    for spec in SOUND_SPECS:
        entry = sound_entry(spec)
        existing = next((s for s in sounds if s.get("id") == spec.id), None)
        if existing is None:
            sounds.append(entry)
        else:
            existing_name = existing.get("name", spec.name)
            existing.clear()
            existing.update(entry)
            if preserve_names:
                existing["name"] = existing_name

    # The bundled manifests are alphabetically ordered by id.
    groups.sort(key=lambda item: item["id"])
    tags.sort(key=lambda item: item["id"])
    sounds.sort(key=lambda item: item["id"])
    manifest["updatedAt"] = updated_at

    text = json.dumps(manifest, sort_keys=True, separators=(",", ":"), ensure_ascii=True)
    path.write_text(text, encoding="utf-8")


def update_manifests(assets_dir: Path, updated_at: int) -> None:
    for path in sorted(assets_dir.glob("library-manifest.json*")):
        preserve = path.name != "library-manifest.json"
        update_manifest(path, updated_at, preserve_names=preserve)
        print(f"[manifest] updated {path.name}")


# ---------------------------------------------------------------------------
# Verification
# ---------------------------------------------------------------------------


def seam_metrics(x: np.ndarray) -> Dict[str, object]:
    """Measure the discontinuity at the loop boundary against normal sample deltas."""
    result: Dict[str, object] = {}
    for channel in range(x.shape[1]):
        xc = x[:, channel]
        deltas = np.abs(np.diff(xc))
        seam = float(abs(xc[0] - xc[-1]))
        result[f"ch{channel}"] = {
            "seam": seam,
            "median": float(np.median(deltas)),
            "p999": float(np.percentile(deltas, 99.9)),
            "max": float(deltas.max()),
            "percentile": float((deltas < seam).mean() * 100.0),
        }

    window = min(int(0.1 * SAMPLE_RATE), len(x) // 2)
    result["rms_before"] = float(np.sqrt(np.mean(x[-window:].astype(np.float64) ** 2)))
    result["rms_after"] = float(np.sqrt(np.mean(x[:window].astype(np.float64) ** 2)))
    return result


def verify_manifest(
    path: Path,
    assets_dir: Path,
    strict_names: bool,
    specs: Sequence[SoundSpec],
) -> List[str]:
    errors: List[str] = []
    try:
        manifest = json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:  # noqa: BLE001 - report, do not crash verification
        return [f"{path.name}: invalid JSON: {exc}"]

    if not isinstance(manifest.get("updatedAt"), int):
        errors.append(f"{path.name}: updatedAt is not an integer")
    if manifest.get("segmentsBasePath") != "segments":
        errors.append(f"{path.name}: unexpected segmentsBasePath")

    group_ids = {g.get("id") for g in manifest.get("groups", [])}
    tag_ids = {t.get("id") for t in manifest.get("tags", [])}
    sound_ids = [s.get("id") for s in manifest.get("sounds", [])]
    if len(sound_ids) != len(set(sound_ids)):
        errors.append(f"{path.name}: duplicate sound ids")

    for group_id, group_name in GROUPS:
        if group_id not in group_ids:
            errors.append(f"{path.name}: missing group {group_id}")
        elif strict_names:
            entry = next(g for g in manifest["groups"] if g["id"] == group_id)
            if entry.get("name") != group_name:
                errors.append(f"{path.name}: group {group_id} name is {entry.get('name')!r}")

    for tag_id, tag_name in TAGS:
        if tag_id not in tag_ids:
            errors.append(f"{path.name}: missing tag {tag_id}")
        elif strict_names:
            entry = next(t for t in manifest["tags"] if t["id"] == tag_id)
            if entry.get("name") != tag_name:
                errors.append(f"{path.name}: tag {tag_id} name is {entry.get('name')!r}")

    sounds_by_id = {s.get("id"): s for s in manifest.get("sounds", [])}
    for spec in specs:
        entry = sounds_by_id.get(spec.id)
        if entry is None:
            errors.append(f"{path.name}: missing sound {spec.id}")
            continue
        if entry.get("groupId") != spec.group_id:
            errors.append(f"{path.name}: {spec.id} groupId is {entry.get('groupId')!r}")
        if entry.get("maxSilence") != 0:
            errors.append(f"{path.name}: {spec.id} maxSilence is not 0")
        if entry.get("segments") != [{"isFree": True, "name": spec.id}]:
            errors.append(f"{path.name}: {spec.id} segments are {entry.get('segments')!r}")
        if sorted(entry.get("tags", [])) != sorted(spec.tags):
            errors.append(f"{path.name}: {spec.id} tags are {entry.get('tags')!r}")
        if entry.get("sources") != [SOURCE]:
            errors.append(f"{path.name}: {spec.id} sources are {entry.get('sources')!r}")
        if strict_names and entry.get("name") != spec.name:
            errors.append(f"{path.name}: {spec.id} name is {entry.get('name')!r}")
        icon = entry.get("icon", "")
        if not icon.startswith("data:image/svg+xml,"):
            errors.append(f"{path.name}: {spec.id} icon is not an SVG data URI")
        else:
            decoded = unquote(icon[len("data:image/svg+xml,"):])
            if not decoded.lstrip().startswith("<svg") or not decoded.rstrip().endswith("</svg>"):
                errors.append(f"{path.name}: {spec.id} icon is not well-formed SVG")

        main_mp3, bridge_mp3 = asset_paths(assets_dir, spec)
        if not main_mp3.exists():
            errors.append(f"{path.name}: missing {main_mp3.relative_to(assets_dir)}")
        if not bridge_mp3.exists():
            errors.append(f"{path.name}: missing {bridge_mp3.relative_to(assets_dir)}")

    # Cross-reference integrity for the whole manifest.
    for sound in manifest.get("sounds", []):
        if sound.get("groupId") not in group_ids:
            errors.append(f"{path.name}: sound {sound.get('id')} references unknown group")
        for tag_id in sound.get("tags", []):
            if tag_id not in tag_ids:
                errors.append(f"{path.name}: sound {sound.get('id')} references unknown tag {tag_id}")

    return errors


def verify_audio(spec: SoundSpec, assets_dir: Path) -> Tuple[List[str], Dict[str, object]]:
    errors: List[str] = []
    info: Dict[str, object] = {}
    main_mp3, bridge_mp3 = asset_paths(assets_dir, spec)
    expected_duration = NOISE_DURATION if spec.kind == "noise" else FOCUS_DURATION
    bridge_seconds = NOISE_BRIDGE if spec.kind == "noise" else FOCUS_BRIDGE

    for label, path, expected in (
        ("main", main_mp3, expected_duration),
        ("bridge", bridge_mp3, bridge_seconds),
    ):
        if not path.exists():
            errors.append(f"{spec.id}: missing {label} file")
            continue
        probe = ffprobe_file(path)
        info[f"{label}_probe"] = probe
        if probe["codec_name"] != "mp3":
            errors.append(f"{spec.id} {label}: codec is {probe['codec_name']!r}")
        if probe["sample_rate"] != SAMPLE_RATE:
            errors.append(f"{spec.id} {label}: sample rate is {probe['sample_rate']}")
        if probe["channels"] != CHANNELS:
            errors.append(f"{spec.id} {label}: channels is {probe['channels']}")
        if probe["stream_bit_rate"] != BITRATE_BPS:
            errors.append(f"{spec.id} {label}: bitrate is {probe['stream_bit_rate']}")
        if abs(probe["format_duration"] - expected) > 0.1:
            errors.append(
                f"{spec.id} {label}: duration {probe['format_duration']:.3f}s "
                f"does not match {expected:.1f}s"
            )

    if errors:
        return errors, info

    main = decode_mp3(main_mp3)
    expected_samples = int(round(expected_duration * SAMPLE_RATE))
    if abs(len(main) - expected_samples) > 1:
        errors.append(
            f"{spec.id}: decoded main has {len(main)} samples, expected {expected_samples}"
        )
    info["decoded_samples"] = len(main)

    seams = seam_metrics(main)
    info["seams"] = seams
    for channel in ("ch0", "ch1"):
        metrics = seams[channel]
        if metrics["seam"] > metrics["p999"]:
            errors.append(
                f"{spec.id}: {channel} seam {metrics['seam']:.5f} exceeds "
                f"p99.9 adjacent delta {metrics['p999']:.5f}"
            )
    if seams["rms_before"] > 0 and seams["rms_after"] > 0:
        ratio_db = lin_to_db(seams["rms_after"] / seams["rms_before"])
        info["seam_rms_ratio_db"] = ratio_db
        if abs(ratio_db) > 3.0:
            errors.append(f"{spec.id}: seam RMS jumps by {ratio_db:+.2f} dB")

    lufs, true_peak = measure_loudness(main_mp3)
    info["lufs"] = lufs
    info["true_peak"] = true_peak
    if abs(lufs - TARGET_LUFS) > 0.7:
        errors.append(f"{spec.id}: loudness {lufs:.2f} LUFS is not within 0.7 LU of {TARGET_LUFS}")
    if true_peak > PEAK_CEILING_DB + 0.05:
        errors.append(f"{spec.id}: true peak {true_peak:.2f} dBTP exceeds {PEAK_CEILING_DB}")

    bridge = decode_mp3(bridge_mp3)
    info["bridge_decoded_samples"] = len(bridge)
    bridge_lufs, bridge_peak = measure_loudness(bridge_mp3)
    info["bridge_lufs"] = bridge_lufs
    info["bridge_true_peak"] = bridge_peak
    if bridge_peak > true_peak + 0.1:
        errors.append(
            f"{spec.id}: bridge true peak {bridge_peak:.2f} dBTP is above main {true_peak:.2f}"
        )
    # The bridge is derived from the main; its first sample should match the
    # main's first sample and its last sample should be close to the main's last.
    start_delta = float(np.abs(bridge[0] - main[0]).max())
    end_delta = float(np.abs(bridge[-1] - main[-1]).max())
    info["bridge_start_delta"] = start_delta
    info["bridge_end_delta"] = end_delta
    if start_delta > 0.02:
        errors.append(f"{spec.id}: bridge start does not match main start ({start_delta:.4f})")
    if end_delta > 0.05:
        errors.append(f"{spec.id}: bridge end does not match main end ({end_delta:.4f})")

    return errors, info


def run_verification(assets_dir: Path, specs: Sequence[SoundSpec]) -> int:
    print("\n=== Verification ===")
    errors: List[str] = []

    manifests = sorted(assets_dir.glob("library-manifest.json*"))
    if not manifests:
        print(f"no manifests found under {assets_dir}")
        return 1

    updated_at_values = set()
    for path in manifests:
        strict = path.name == "library-manifest.json"
        errors.extend(verify_manifest(path, assets_dir, strict_names=strict, specs=specs))
        try:
            updated_at_values.add(json.loads(path.read_text(encoding="utf-8"))["updatedAt"])
        except Exception:  # noqa: BLE001 - already reported above
            pass

    if len(updated_at_values) > 1:
        errors.append(f"manifests have inconsistent updatedAt values: {sorted(updated_at_values)}")

    total_bytes = 0
    print(
        f"{'sound':<16} {'dur':>6} {'main MB':>8} {'br KB':>7} "
        f"{'LUFS':>7} {'dBTP':>7} {'seam%':>7} {'rmsΔ':>7}"
    )
    for spec in specs:
        sound_errors, info = verify_audio(spec, assets_dir)
        errors.extend(sound_errors)
        if "lufs" in info:
            seams = info["seams"]
            seam_pct = max(seams["ch0"]["percentile"], seams["ch1"]["percentile"])
            rms_delta = info.get("seam_rms_ratio_db", 0.0)
            main_mp3, bridge_mp3 = asset_paths(assets_dir, spec)
            main_size = main_mp3.stat().st_size if main_mp3.exists() else 0
            bridge_size = bridge_mp3.stat().st_size if bridge_mp3.exists() else 0
            total_bytes += main_size + bridge_size
            print(
                f"{spec.id:<16} {info['decoded_samples'] / SAMPLE_RATE:6.1f} "
                f"{main_size / 1e6:8.2f} {bridge_size / 1e3:7.0f} "
                f"{info['lufs']:7.2f} {info['true_peak']:7.2f} "
                f"{seam_pct:7.2f} {rms_delta:+7.2f}"
            )
        else:
            print(f"{spec.id:<16} (missing audio)")

    print(f"\ntotal new audio: {total_bytes / 1e6:.2f} MB")

    if errors:
        print(f"\n{len(errors)} verification error(s):")
        for error in errors:
            print(f"  - {error}")
        return 1

    print("\nAll checks passed.")
    return 0


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument(
        "--assets-dir", type=Path,
        default=Path(__file__).resolve().parents[1] / "app" / "src" / "main" / "assets" / "library",
        help="bundled library directory (default: app/src/main/assets/library)",
    )
    parser.add_argument("--force", action="store_true", help="regenerate audio even if it exists")
    parser.add_argument("--verify-only", action="store_true", help="verify existing assets without generating")
    parser.add_argument(
        "--updated-at", type=int, default=None,
        help="pin the manifest updatedAt epoch millis (default: current time)",
    )
    parser.add_argument(
        "--only", type=str, default=None,
        help="comma-separated sound ids to generate/verify (manifest entries are always all added)",
    )
    parser.add_argument("--no-verify", action="store_true", help="skip the verification pass")
    args = parser.parse_args(argv)

    assets_dir: Path = args.assets_dir
    if not assets_dir.exists():
        parser.error(f"assets directory does not exist: {assets_dir}")

    selected_ids = None
    if args.only:
        selected_ids = {item.strip() for item in args.only.split(",") if item.strip()}
        unknown = selected_ids - {spec.id for spec in SOUND_SPECS}
        if unknown:
            parser.error(f"unknown sound ids: {sorted(unknown)}")
    specs = [spec for spec in SOUND_SPECS if selected_ids is None or spec.id in selected_ids]

    if not args.verify_only:
        updated_at = args.updated_at if args.updated_at is not None else int(time.time() * 1000)
        for spec in specs:
            render_sound(spec, assets_dir, force=args.force)
        update_manifests(assets_dir, updated_at)

    if args.no_verify:
        return 0
    return run_verification(assets_dir, specs)


if __name__ == "__main__":
    sys.exit(main())
