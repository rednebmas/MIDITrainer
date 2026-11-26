#!/usr/bin/env bash
# Renders Tunerval's spoken prompts with ElevenLabs into MIDITrainer/Resources/TunervalVoice.
# Usage: ELEVENLABS_API_KEY=... scripts/tunerval_voice/generate.sh <voice_id>
set -euo pipefail

voice_id="${1:?usage: generate.sh <voice_id>}"
: "${ELEVENLABS_API_KEY:?set ELEVENLABS_API_KEY}"
out="$(cd "$(dirname "$0")/../.." && pwd)/MIDITrainer/Resources/TunervalVoice"
mkdir -p "$out"

names=("minor second" "major second" "minor third" "major third" "perfect fourth" "tritone"
       "perfect fifth" "minor sixth" "major sixth" "minor seventh" "major seventh" "octave")

render() {
  local file="$1" text="$2" tmp
  tmp="$(mktemp)"
  curl -sS --fail-with-body -X POST \
    "https://api.elevenlabs.io/v1/text-to-speech/${voice_id}?output_format=mp3_44100_128" \
    -H "xi-api-key: ${ELEVENLABS_API_KEY}" -H "Content-Type: application/json" \
    -d "{\"text\": \"${text}\", \"model_id\": \"eleven_multilingual_v2\"}" -o "$tmp"
  if command -v ffmpeg >/dev/null; then
    ffmpeg -loglevel error -y -i "$tmp" \
      -af "silenceremove=start_periods=1:start_threshold=-50dB,areverse,silenceremove=start_periods=1:start_threshold=-50dB,areverse" \
      -ar 44100 -ac 1 -b:a 96k "$out/$file.mp3"
    rm "$tmp"
  else
    mv "$tmp" "$out/$file.mp3"
  fi
  echo "$file: $text"
}

render tunerval-unison "Unison."
render tunerval-incorrect "Incorrect."
for i in "${!names[@]}"; do
  render "tunerval-up-$((i + 1))" "Ascending ${names[$i]}."
  render "tunerval-down-$((i + 1))" "Descending ${names[$i]}."
done
echo "$voice_id" > "$(dirname "$0")/voice_id.txt"
