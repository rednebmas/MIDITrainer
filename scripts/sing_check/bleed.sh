#!/bin/bash
# Usage: scripts/sing_check/bleed.sh <session dir with TRACK01.WAV voice and TRACK03.WAV piano>
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
session="$1"
work="${TMPDIR:-/tmp}/sing_check"
samples="$work/piano_samples"
mkdir -p "$samples"

ffmpeg -v error -y -i "$session/TRACK01.WAV" -ac 1 -ar 44100 -f f32le "$work/voice.f32"
ffmpeg -v error -y -i "$session/TRACK03.WAV" -ac 1 -ar 44100 -f f32le "$work/piano.f32"
names=(C Cs D Ds E F Fs G Gs A As B)
for note in $(seq 40 84); do
    file="$root/MIDITrainer/Resources/PianoSamples/Piano.ff.${names[$((note % 12))]}$((note / 12 - 1)).mp3"
    [ -f "$file" ] && ffmpeg -v error -y -i "$file" -ac 1 -ar 44100 -f f32le "$samples/p$note.f32"
done

swiftc -O -o "$work/sing_bleed" \
    "$root"/MIDITrainer/Domain/Singing/*.swift \
    "$root/MIDITrainer/Domain/Music/MusicTheory.swift" "$root/MIDITrainer/Domain/Music/IntervalName.swift" \
    "$root/scripts/sing_check/Recording.swift" \
    "$root/scripts/sing_check/bleed/main.swift"

"$work/sing_bleed" "$work/voice.f32" "$work/piano.f32" "$samples"
