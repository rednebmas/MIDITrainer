#!/usr/bin/env python3
"""Renders the chime that marks a streak of clean passes in Lessons into MIDITrainer/Resources/LessonChimes.

The chime is one sound, a rising run up a chord, and the app plays it on the chord and in the octave of the
music being played. So there is a clip for each chord: major and minor, starting on every note of
`LessonChime.roots`. A clip's name is `LessonChime.resourceName`.

Usage: scripts/venv-python.sh scripts/lesson_chimes/generate.py [folder]
Needs ffmpeg. Every clip is synthesized here, so nobody else's recording ends up in this public repo.
"""
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

import numpy as np

RATE = 44_100
PEAK = 0.89
REVERB_SECONDS = 0.7
REVERB_SHARE = 0.16
RING_SECONDS = 1.8
FADE_SECONDS = 0.6

ROOTS = range(60, 84)
THIRDS = {"major": 4, "minor": 3}
# How a struck bar rings: each partial is (multiple of the note's pitch, loudness, seconds to fall to 1/e).
BAR = [(1.0, 1.0, 0.40), (2.756, 0.30, 0.15), (5.404, 0.12, 0.06)]
# The run: (seconds after the start, loudness) of the root, the third, the fifth and the octave.
RUN = [(0.0, 0.7), (0.075, 0.8), (0.15, 0.9), (0.225, 1.0)]


def hertz(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def strike(midi, seconds):
    """One struck note. Higher notes die away sooner, as they do on a real instrument."""
    time = np.arange(int(seconds * RATE)) / RATE
    pitch = hertz(midi)
    shorter = (hertz(84) / pitch) ** 0.4
    note = sum(
        loudness * np.exp(-time / (decay * shorter)) * np.sin(2 * np.pi * pitch * multiple * time)
        for multiple, loudness, decay in BAR
    )
    attack = np.minimum(time / 0.003, 1.0)
    return note * np.sin(attack * np.pi / 2) ** 2


def room():
    """A small room's echo: noise that dies away, duller as it goes."""
    time = np.arange(int(REVERB_SECONDS * RATE)) / RATE
    noise = np.random.default_rng(7).standard_normal(time.size) * np.exp(-time / 0.16)
    smooth = np.convolve(noise, np.ones(6) / 6, mode="same")
    return smooth / np.sqrt(np.sum(smooth**2))


def with_room(dry):
    size = dry.size + int(REVERB_SECONDS * RATE)
    spectrum = np.fft.rfft(dry, size) * np.fft.rfft(room(), size)
    wet = np.fft.irfft(spectrum, size)
    return np.pad(dry, (0, size - dry.size)) + REVERB_SHARE * wet


def fade_out():
    return np.cos(np.linspace(0.0, np.pi / 2, int(FADE_SECONDS * RATE))) ** 2


def render(root, third):
    """The notes ring on after the last one is struck, and fade out before the room does."""
    seconds = RUN[-1][0] + RING_SECONDS
    sound = np.zeros(int(seconds * RATE))
    for step, (start, loudness) in zip((0, third, 7, 12), RUN):
        first = int(start * RATE)
        sound[first:] += loudness * strike(root + step, seconds)[: sound.size - first]
    sound[-fade_out().size :] *= fade_out()
    sound = with_room(sound)
    return sound * PEAK / np.max(np.abs(sound))


def write_mp3(sound, path):
    with tempfile.NamedTemporaryFile(suffix=".wav") as scratch:
        with wave.open(scratch.name, "wb") as out:
            out.setnchannels(1)
            out.setsampwidth(2)
            out.setframerate(RATE)
            out.writeframes((sound * 32767).astype("<i2").tobytes())
        subprocess.run(
            ["ffmpeg", "-loglevel", "error", "-y", "-i", scratch.name, "-ar", str(RATE), "-ac", "1", "-b:a", "96k", str(path)],
            check=True,
        )


def main():
    resources = Path(__file__).resolve().parents[2] / "MIDITrainer" / "Resources" / "LessonChimes"
    folder = Path(sys.argv[1]) if len(sys.argv) > 1 else resources
    folder.mkdir(parents=True, exist_ok=True)
    for mode, third in THIRDS.items():
        for root in ROOTS:
            write_mp3(render(root, third), folder / f"lesson-chime-{mode}-{root}.mp3")
    print(f"{len(THIRDS) * len(ROOTS)} chimes in {folder}")


if __name__ == "__main__":
    main()
