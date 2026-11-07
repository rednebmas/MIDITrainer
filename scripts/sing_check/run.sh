#!/bin/bash
# Usage: scripts/sing_check/run.sh <session dir with TRACK01.WAV voice and TRACK03.WAV piano>
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
session="$1"
work="${TMPDIR:-/tmp}/sing_check"
mkdir -p "$work"

decode() { ffmpeg -v error -y -i "$1" -ac 1 -ar 44100 -f f32le "$2"; }
decode "$session/TRACK01.WAV" "$work/voice.f32"
decode "$session/TRACK03.WAV" "$work/piano.f32"

swiftc -O -o "$work/sing_check" \
    "$root"/MIDITrainer/Domain/Singing/*.swift \
    "$root/MIDITrainer/Domain/Music/MusicTheory.swift" "$root/MIDITrainer/Domain/Music/IntervalName.swift" \
    "$root/scripts/sing_check/main.swift" "$root/scripts/sing_check/Recording.swift"

"$work/sing_check" "$work/voice.f32" "$work/piano.f32" 44100
