#!/usr/bin/env python3
"""Compose looping SNES-style field themes for Frostfield, Jade Forest, and Lantern City.

The Barren Wasteland walking theme is a sparse western SNES loop: about 84 BPM,
16 bars, pulse lead, triangle bass, and light noise percussion. These three
tracks keep that same walking form and only shift color for ice, forest, and city.
"""

from __future__ import annotations

import math
import os
import subprocess
import wave

import numpy as np

SR = 48000
BPM = 84.0
BARS = 16
BEATS_PER_BAR = 4
BEAT = 60.0 / BPM
DURATION = BARS * BEATS_PER_BAR * BEAT
N_SAMPLES = int(round(DURATION * SR))

NOTE_INDEX = {
    "C": 0,
    "C#": 1,
    "Db": 1,
    "D": 2,
    "D#": 3,
    "Eb": 3,
    "E": 4,
    "F": 5,
    "F#": 6,
    "Gb": 6,
    "G": 7,
    "G#": 8,
    "Ab": 8,
    "A": 9,
    "A#": 10,
    "Bb": 10,
    "B": 11,
}


def midi_hz(name: str) -> float:
    pitch = name[:-1]
    octave = int(name[-1])
    midi = 12 * (octave + 1) + NOTE_INDEX[pitch]
    return 440.0 * (2.0 ** ((midi - 69) / 12.0))


def env_adsr(n: int, attack: float, decay: float, sustain: float, release: float) -> np.ndarray:
    a = max(1, int(attack * SR))
    d = max(1, int(decay * SR))
    r = max(1, int(release * SR))
    out = np.zeros(n, dtype=np.float32)
    if n <= 0:
        return out
    a = min(a, n)
    out[:a] = np.linspace(0.0, 1.0, a, dtype=np.float32)
    remain = n - a
    if remain <= 0:
        return out
    d = min(d, remain)
    out[a : a + d] = np.linspace(1.0, sustain, d, dtype=np.float32)
    body_end = max(a + d, n - r)
    if body_end > a + d:
        out[a + d : body_end] = sustain
    rel_start = min(body_end, n)
    if rel_start < n:
        start_level = out[rel_start - 1] if rel_start > 0 else sustain
        out[rel_start:] = np.linspace(start_level, 0.0, n - rel_start, dtype=np.float32)
    return out


def pulse_wave(freq: float, n: int, duty: float, vibrato_hz: float = 0.0, vibrato_depth: float = 0.0) -> np.ndarray:
    t = np.arange(n, dtype=np.float32) / SR
    if vibrato_depth > 0.0 and vibrato_hz > 0.0:
        freq_t = freq * (1.0 + vibrato_depth * np.sin(2.0 * math.pi * vibrato_hz * t))
        phase = np.cumsum(freq_t) / SR
    else:
        phase = t * freq
    return np.where(np.mod(phase, 1.0) < duty, 1.0, -1.0).astype(np.float32)


def triangle_wave(freq: float, n: int) -> np.ndarray:
    t = np.arange(n, dtype=np.float32) / SR
    phase = np.mod(t * freq, 1.0)
    return (2.0 * np.abs(2.0 * phase - 1.0) - 1.0).astype(np.float32)


def noise_burst(n: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    return rng.uniform(-1.0, 1.0, n).astype(np.float32)


def lowpass(signal: np.ndarray, cutoff: float) -> np.ndarray:
    if cutoff <= 0.0 or len(signal) == 0:
        return signal
    spectrum = np.fft.rfft(signal)
    freqs = np.fft.rfftfreq(len(signal), 1.0 / SR)
    spectrum[freqs > cutoff] *= 0.08
    return np.fft.irfft(spectrum, n=len(signal)).astype(np.float32)


def place(buf: np.ndarray, start: int, wave: np.ndarray, gain: float) -> None:
    if start >= len(buf) or gain == 0.0:
        return
    end = min(len(buf), start + len(wave))
    buf[start:end] += wave[: end - start] * gain


def note_pulse(
    name: str,
    beats: float,
    duty: float,
    attack: float,
    decay: float,
    sustain: float,
    release: float,
    vibrato_hz: float = 4.6,
    vibrato_depth: float = 0.006,
) -> np.ndarray:
    n = max(1, int(beats * BEAT * SR))
    wave = pulse_wave(midi_hz(name), n, duty, vibrato_hz, vibrato_depth)
    return wave * env_adsr(n, attack, decay, sustain, release)


def note_triangle(name: str, beats: float, attack: float, release: float) -> np.ndarray:
    n = max(1, int(beats * BEAT * SR))
    wave = triangle_wave(midi_hz(name), n)
    return wave * env_adsr(n, attack, 0.04, 0.82, release)


def hat(seed: int, bright: bool) -> np.ndarray:
    n = int(0.045 * SR)
    wave = noise_burst(n, seed)
    wave = wave * env_adsr(n, 0.001, 0.01, 0.2, 0.03)
    return lowpass(wave, 7000.0 if bright else 4200.0)


def kick(seed: int) -> np.ndarray:
    n = int(0.12 * SR)
    t = np.arange(n, dtype=np.float32) / SR
    freq = 92.0 * np.exp(-t * 18.0) + 38.0
    phase = np.cumsum(freq) / SR
    body = np.sin(2.0 * math.pi * phase).astype(np.float32)
    click = noise_burst(n, seed) * np.exp(-t * 40.0).astype(np.float32)
    wave = 0.85 * body + 0.15 * click
    return wave * env_adsr(n, 0.001, 0.04, 0.25, 0.07)


def snare(seed: int) -> np.ndarray:
    n = int(0.09 * SR)
    t = np.arange(n, dtype=np.float32) / SR
    tone = np.sin(2.0 * math.pi * 180.0 * t).astype(np.float32)
    noise = noise_burst(n, seed)
    wave = 0.35 * tone + 0.65 * noise
    return lowpass(wave * env_adsr(n, 0.001, 0.03, 0.2, 0.05), 5200.0)


def render_theme(spec: dict) -> np.ndarray:
    left = np.zeros(N_SAMPLES, dtype=np.float32)
    right = np.zeros(N_SAMPLES, dtype=np.float32)
    lead_duty = float(spec["lead_duty"])
    harm_duty = float(spec["harm_duty"])
    lead_gain = float(spec["lead_gain"])
    harm_gain = float(spec["harm_gain"])
    bass_gain = float(spec["bass_gain"])
    drum_gain = float(spec["drum_gain"])
    sparkle_gain = float(spec.get("sparkle_gain", 0.0))
    cutoff = float(spec["lead_cutoff"])

    def beat_sample(bar: int, beat: float) -> int:
        return int(round(((bar * BEATS_PER_BAR) + beat) * BEAT * SR))

    for bar, chord in enumerate(spec["chords"]):
        bass_name = chord["bass"]
        fifth_name = chord["fifth"]
        for beat, name, length in (
            (0.0, bass_name, 1.6),
            (2.0, fifth_name, 1.4),
        ):
            wave = note_triangle(name, length, 0.01, 0.12)
            start = beat_sample(bar, beat)
            place(left, start, wave, bass_gain)
            place(right, start, wave, bass_gain)

        harm = chord["harm"]
        for i, beat in enumerate((0.5, 1.5, 2.5, 3.5)):
            name = harm[i % len(harm)]
            wave = note_pulse(name, 0.42, harm_duty, 0.01, 0.08, 0.45, 0.08, 3.8, 0.003)
            wave = lowpass(wave, cutoff * 0.85)
            start = beat_sample(bar, beat)
            place(left, start, wave, harm_gain * 0.72)
            place(right, start, wave, harm_gain)

        if drum_gain > 0.0:
            k = kick(1000 + bar)
            h1 = hat(2000 + bar * 4, spec.get("bright_hats", False))
            h2 = hat(2100 + bar * 4, spec.get("bright_hats", False))
            s = snare(3000 + bar)
            start = beat_sample(bar, 0.0)
            place(left, start, k, drum_gain * 0.9)
            place(right, start, k, drum_gain * 0.9)
            start = beat_sample(bar, 1.0)
            place(left, start, h1, drum_gain * 0.28)
            place(right, start, h1, drum_gain * 0.34)
            if spec.get("snare", True):
                start = beat_sample(bar, 2.0)
                place(left, start, s, drum_gain * 0.42)
                place(right, start, s, drum_gain * 0.38)
            start = beat_sample(bar, 3.0)
            place(left, start, h2, drum_gain * 0.26)
            place(right, start, h2, drum_gain * 0.32)

    for event in spec["lead"]:
        bar, beat, name, length = event
        wave = note_pulse(name, length, lead_duty, 0.012, 0.09, 0.62, 0.1)
        wave = lowpass(wave, cutoff)
        start = beat_sample(bar, beat)
        place(left, start, wave, lead_gain)
        place(right, start, wave, lead_gain * 0.86)

    for event in spec.get("sparkle", []):
        bar, beat, name, length = event
        wave = note_pulse(name, length, 0.125, 0.004, 0.05, 0.28, 0.08, 6.2, 0.01)
        wave = lowpass(wave, cutoff * 1.15)
        start = beat_sample(bar, beat)
        place(left, start, wave, sparkle_gain * 0.7)
        place(right, start, wave, sparkle_gain)

    left = lowpass(left, cutoff)
    right = lowpass(right, cutoff)

    # Short stereo delay, close to a light SNES echo, then a tiny loop fade.
    delay = int(0.18 * SR)
    echo_l = np.zeros_like(left)
    echo_r = np.zeros_like(right)
    echo_l[delay:] = right[:-delay] * 0.16
    echo_r[delay:] = left[:-delay] * 0.16
    left = left + echo_l
    right = right + echo_r

    fade = int(0.012 * SR)
    ramp = np.linspace(0.0, 1.0, fade, dtype=np.float32)
    left[:fade] *= ramp
    right[:fade] *= ramp
    left[-fade:] *= ramp[::-1]
    right[-fade:] *= ramp[::-1]

    stereo = np.stack([left, right], axis=1)
    peak = float(np.max(np.abs(stereo))) or 1.0
    stereo *= 0.84 / peak
    rms = float(np.sqrt(np.mean(stereo ** 2)))
    if rms > 0.0:
        stereo *= min(1.15, 0.19 / rms)
        peak = float(np.max(np.abs(stereo)))
        if peak > 0.92:
            stereo *= 0.92 / peak
    return np.clip(stereo, -1.0, 1.0)


def write_wav(path: str, stereo: np.ndarray) -> None:
    pcm = np.clip(stereo * 32767.0, -32768, 32767).astype(np.int16)
    with wave.open(path, "wb") as handle:
        handle.setnchannels(2)
        handle.setsampwidth(2)
        handle.setframerate(SR)
        handle.writeframes(pcm.tobytes())


def encode_ogg(wav_path: str, ogg_path: str) -> None:
    subprocess.check_call(
        [
            "ffmpeg",
            "-y",
            "-i",
            wav_path,
            "-c:a",
            "libvorbis",
            "-b:a",
            "192k",
            "-ar",
            "48000",
            "-ac",
            "2",
            ogg_path,
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


def frostfield_spec() -> dict:
    # Ice: same walking pulse as the wastes, thinner duty, open fifths, cooler D minor.
    chords = []
    progression = [
        ("D2", "A2", ["A3", "D4", "F4"]),
        ("D2", "A2", ["A3", "D4", "F4"]),
        ("Bb1", "F2", ["F3", "Bb3", "D4"]),
        ("Bb1", "F2", ["F3", "Bb3", "D4"]),
        ("G1", "D2", ["D3", "G3", "Bb3"]),
        ("G1", "D2", ["D3", "G3", "Bb3"]),
        ("A1", "E2", ["E3", "A3", "C#4"]),
        ("A1", "E2", ["E3", "A3", "C#4"]),
        ("D2", "A2", ["A3", "D4", "F4"]),
        ("C2", "G2", ["G3", "C4", "E4"]),
        ("Bb1", "F2", ["F3", "Bb3", "D4"]),
        ("A1", "E2", ["E3", "A3", "C#4"]),
        ("D2", "A2", ["A3", "D4", "F4"]),
        ("G1", "D2", ["D3", "G3", "Bb3"]),
        ("A1", "E2", ["E3", "A3", "C#4"]),
        ("D2", "A2", ["A3", "D4", "F4"]),
    ]
    for bass, fifth, harm in progression:
        chords.append({"bass": bass, "fifth": fifth, "harm": harm})
    lead = [
        (0, 0.0, "A4", 1.5),
        (0, 2.0, "F4", 1.0),
        (0, 3.0, "D5", 0.8),
        (1, 0.0, "A4", 2.0),
        (1, 2.5, "E5", 1.2),
        (2, 0.0, "F4", 1.5),
        (2, 2.0, "D5", 1.5),
        (3, 0.0, "Bb4", 1.0),
        (3, 1.5, "A4", 1.0),
        (3, 3.0, "F4", 0.8),
        (4, 0.0, "G4", 1.5),
        (4, 2.0, "D5", 1.5),
        (5, 0.0, "Bb4", 2.0),
        (5, 2.5, "G4", 1.2),
        (6, 0.0, "A4", 1.5),
        (6, 2.0, "E5", 1.0),
        (6, 3.0, "C#5", 0.8),
        (7, 0.0, "A4", 3.2),
        (8, 0.0, "D5", 1.5),
        (8, 2.0, "A4", 1.5),
        (9, 0.0, "E5", 1.0),
        (9, 1.5, "D5", 1.0),
        (9, 3.0, "C5", 0.8),
        (10, 0.0, "D5", 1.5),
        (10, 2.0, "F4", 1.5),
        (11, 0.0, "E5", 2.0),
        (11, 2.5, "A4", 1.2),
        (12, 0.0, "F5", 1.5),
        (12, 2.0, "D5", 1.5),
        (13, 0.0, "Bb4", 1.0),
        (13, 1.5, "D5", 1.0),
        (13, 3.0, "G4", 0.8),
        (14, 0.0, "A4", 1.5),
        (14, 2.0, "C#5", 1.5),
        (15, 0.0, "D5", 2.0),
        (15, 2.5, "A4", 1.2),
    ]
    sparkle = [
        (1, 3.5, "A5", 0.3),
        (3, 3.5, "F5", 0.3),
        (5, 3.5, "D5", 0.3),
        (7, 3.5, "E5", 0.3),
        (9, 3.5, "G5", 0.3),
        (11, 3.5, "A5", 0.3),
        (13, 3.5, "D5", 0.3),
        (15, 3.5, "F5", 0.3),
    ]
    return {
        "chords": chords,
        "lead": lead,
        "sparkle": sparkle,
        "lead_duty": 0.125,
        "harm_duty": 0.25,
        "lead_gain": 0.20,
        "harm_gain": 0.07,
        "bass_gain": 0.22,
        "drum_gain": 0.10,
        "sparkle_gain": 0.055,
        "lead_cutoff": 5200.0,
        "snare": False,
        "bright_hats": True,
    }


def jade_forest_spec() -> dict:
    # Forest: same walking pulse, warmer duty, stepwise pentatonic line, light leaf motion.
    chords = []
    progression = [
        ("E2", "B2", ["B3", "E4", "G4"]),
        ("E2", "B2", ["B3", "E4", "G4"]),
        ("C2", "G2", ["G3", "C4", "E4"]),
        ("C2", "G2", ["G3", "C4", "E4"]),
        ("G1", "D2", ["D3", "G3", "B3"]),
        ("G1", "D2", ["D3", "G3", "B3"]),
        ("D2", "A2", ["A3", "D4", "F#4"]),
        ("D2", "A2", ["A3", "D4", "F#4"]),
        ("E2", "B2", ["B3", "E4", "G4"]),
        ("C2", "G2", ["G3", "C4", "E4"]),
        ("G1", "D2", ["D3", "G3", "B3"]),
        ("D2", "A2", ["A3", "D4", "F#4"]),
        ("E2", "B2", ["B3", "E4", "G4"]),
        ("A1", "E2", ["E3", "A3", "C4"]),
        ("D2", "A2", ["A3", "D4", "F#4"]),
        ("E2", "B2", ["B3", "E4", "G4"]),
    ]
    for bass, fifth, harm in progression:
        chords.append({"bass": bass, "fifth": fifth, "harm": harm})
    lead = [
        (0, 0.0, "E4", 1.0),
        (0, 1.0, "G4", 1.0),
        (0, 2.0, "A4", 1.5),
        (1, 0.0, "B4", 1.5),
        (1, 2.0, "G4", 1.5),
        (2, 0.0, "E4", 1.0),
        (2, 1.0, "G4", 1.0),
        (2, 2.0, "C5", 1.5),
        (3, 0.0, "B4", 2.0),
        (3, 2.5, "G4", 1.2),
        (4, 0.0, "D4", 1.0),
        (4, 1.0, "G4", 1.0),
        (4, 2.0, "B4", 1.5),
        (5, 0.0, "A4", 1.5),
        (5, 2.0, "G4", 1.5),
        (6, 0.0, "F#4", 1.0),
        (6, 1.0, "A4", 1.0),
        (6, 2.0, "D5", 1.5),
        (7, 0.0, "B4", 3.2),
        (8, 0.0, "E4", 1.0),
        (8, 1.0, "G4", 1.0),
        (8, 2.0, "B4", 1.5),
        (9, 0.0, "C5", 1.5),
        (9, 2.0, "G4", 1.5),
        (10, 0.0, "B4", 1.0),
        (10, 1.0, "D5", 1.0),
        (10, 2.0, "B4", 1.5),
        (11, 0.0, "A4", 2.0),
        (11, 2.5, "F#4", 1.2),
        (12, 0.0, "G4", 1.0),
        (12, 1.0, "B4", 1.0),
        (12, 2.0, "E5", 1.5),
        (13, 0.0, "C5", 1.5),
        (13, 2.0, "A4", 1.5),
        (14, 0.0, "B4", 1.0),
        (14, 1.0, "A4", 1.0),
        (14, 2.0, "F#4", 1.5),
        (15, 0.0, "G4", 2.0),
        (15, 2.5, "E4", 1.2),
    ]
    sparkle = [
        (2, 3.5, "E5", 0.25),
        (6, 3.5, "A5", 0.25),
        (10, 3.5, "G5", 0.25),
        (14, 3.5, "D5", 0.25),
    ]
    return {
        "chords": chords,
        "lead": lead,
        "sparkle": sparkle,
        "lead_duty": 0.25,
        "harm_duty": 0.5,
        "lead_gain": 0.19,
        "harm_gain": 0.08,
        "bass_gain": 0.23,
        "drum_gain": 0.11,
        "sparkle_gain": 0.04,
        "lead_cutoff": 4300.0,
        "snare": True,
        "bright_hats": False,
    }


def lantern_city_spec() -> dict:
    # City: same walking pulse, a little brighter and more even, still sparse.
    chords = []
    progression = [
        ("C2", "G2", ["G3", "C4", "E4"]),
        ("C2", "G2", ["G3", "C4", "E4"]),
        ("G1", "D2", ["D3", "G3", "B3"]),
        ("G1", "D2", ["D3", "G3", "B3"]),
        ("A1", "E2", ["E3", "A3", "C4"]),
        ("A1", "E2", ["E3", "A3", "C4"]),
        ("F1", "C2", ["C3", "F3", "A3"]),
        ("F1", "C2", ["C3", "F3", "A3"]),
        ("C2", "G2", ["G3", "C4", "E4"]),
        ("E2", "B2", ["B3", "E4", "G4"]),
        ("F1", "C2", ["C3", "F3", "A3"]),
        ("G1", "D2", ["D3", "G3", "B3"]),
        ("C2", "G2", ["G3", "C4", "E4"]),
        ("F1", "C2", ["C3", "F3", "A3"]),
        ("G1", "D2", ["D3", "G3", "B3"]),
        ("C2", "G2", ["G3", "C4", "E4"]),
    ]
    for bass, fifth, harm in progression:
        chords.append({"bass": bass, "fifth": fifth, "harm": harm})
    lead = [
        (0, 0.0, "G4", 1.0),
        (0, 1.0, "E4", 0.5),
        (0, 1.5, "G4", 0.5),
        (0, 2.0, "C5", 1.5),
        (1, 0.0, "B4", 1.0),
        (1, 1.5, "G4", 1.0),
        (1, 3.0, "E4", 0.8),
        (2, 0.0, "D4", 1.0),
        (2, 1.0, "G4", 1.0),
        (2, 2.0, "B4", 1.5),
        (3, 0.0, "A4", 1.5),
        (3, 2.0, "G4", 1.5),
        (4, 0.0, "E4", 1.0),
        (4, 1.0, "A4", 1.0),
        (4, 2.0, "C5", 1.5),
        (5, 0.0, "B4", 2.0),
        (5, 2.5, "A4", 1.2),
        (6, 0.0, "A4", 1.0),
        (6, 1.0, "C5", 1.0),
        (6, 2.0, "F4", 1.5),
        (7, 0.0, "G4", 3.2),
        (8, 0.0, "C5", 1.0),
        (8, 1.0, "B4", 0.5),
        (8, 1.5, "C5", 0.5),
        (8, 2.0, "E5", 1.5),
        (9, 0.0, "D5", 1.5),
        (9, 2.0, "B4", 1.5),
        (10, 0.0, "C5", 1.0),
        (10, 1.0, "A4", 1.0),
        (10, 2.0, "F4", 1.5),
        (11, 0.0, "G4", 2.0),
        (11, 2.5, "B4", 1.2),
        (12, 0.0, "E5", 1.5),
        (12, 2.0, "C5", 1.5),
        (13, 0.0, "A4", 1.0),
        (13, 1.0, "C5", 1.0),
        (13, 2.0, "F4", 1.5),
        (14, 0.0, "G4", 1.5),
        (14, 2.0, "B4", 1.5),
        (15, 0.0, "C5", 2.0),
        (15, 2.5, "G4", 1.2),
    ]
    sparkle = [
        (0, 3.5, "G5", 0.22),
        (4, 3.5, "E5", 0.22),
        (8, 3.5, "C6", 0.22),
        (12, 3.5, "G5", 0.22),
    ]
    return {
        "chords": chords,
        "lead": lead,
        "sparkle": sparkle,
        "lead_duty": 0.25,
        "harm_duty": 0.25,
        "lead_gain": 0.20,
        "harm_gain": 0.075,
        "bass_gain": 0.22,
        "drum_gain": 0.13,
        "sparkle_gain": 0.045,
        "lead_cutoff": 5000.0,
        "snare": True,
        "bright_hats": True,
    }


def main() -> None:
    root = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
    audio_dir = os.path.join(root, "audio")
    tmp_dir = "/tmp/aradell-music"
    os.makedirs(tmp_dir, exist_ok=True)
    tracks = [
        ("frostfield-field", frostfield_spec()),
        ("jade-forest-field", jade_forest_spec()),
        ("lantern-city-field", lantern_city_spec()),
    ]
    for name, spec in tracks:
        stereo = render_theme(spec)
        wav_path = os.path.join(tmp_dir, name + ".wav")
        ogg_path = os.path.join(audio_dir, name + ".ogg")
        write_wav(wav_path, stereo)
        encode_ogg(wav_path, ogg_path)
        rms = float(np.sqrt(np.mean(stereo ** 2)))
        peak = float(np.max(np.abs(stereo)))
        print(f"{name}.ogg  samples={len(stereo)}  rms={rms:.3f}  peak={peak:.3f}")


if __name__ == "__main__":
    main()
