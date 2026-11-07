# Sing mode

A Sing tab that trains Sam to sing the target pitch dead center and to hold it without his unwanted ~5 Hz, ~32-cent vibrato. It uses the iPad's built-in mic and needs no MIDI keyboard.

## Why

Measured from Sam's voice on 2026-11-07 (C, C#, and A major scales against a piano): 92% of 25 note centers were within 50 cents, but only 48% were within 25, with a 28-cent average miss and a +11-cent median. Held notes wobble about 32 cents peak-to-peak at about 5 Hz. He's nearly always on the right note, but off-center and wobbly.

## Behavior

- **Note flow:** the target plays on the shared piano. Sam sings. A pitch line scrolls against a ±25-cent green zone, and a straightness meter shows live wobble width. After the note, a result shows the settled center (cents sharp or flat), the share of settled time in the zone, and the wobble width. The next note follows after about 2 s.
- **Drills:** held notes (random, no immediate repeat), scales (up and back down in the Practice key and scale, within range), jumps (seeded random, a minor third to an octave), and from memory (the reference stops, then 1.5 s of silence before singing).
- **Grading:** the first 0.25 s after voice onset is ignored. Any octave counts: the gap wraps to ±6 semitones. An attempt ends after 3 s of singing or 0.6 s of silence. Six seconds with no voice stops the drill with a message instead of looping the piano.
- **Speaker bleed:** through the speaker, the reference plays for 1.5 s and stops, with a 0.15 s tail, before any frame is graded or drawn. With headphones (wired, A2DP, BLE, or HFP outputs), the reference keeps sounding while Sam sings.
- **Range:** a Settings "Singing" section sets the lowest and highest note, defaulting to A2–A3 and limited to the sampled piano range E2–C6.
- **Progress:** each graded note is stored locally. The Sing screen charts average absolute miss and average wobble per practice day (4 am rollover) for the last 14 days sung.
- **Microphone:** the mic runs only while a drill runs. It stops on Stop, on leaving the tab, on backgrounding, and on an audio interruption. A denied permission shows an explanation and an Open Settings link.

## Measurement

- YIN pitch detection over a 20 ms window after decimating to about 16 kHz, with parabolic interpolation. Frames come every 10 ms.
- Wobble is a port of `SongCoach/spike/vibrato_check.py`: held stretches break on unvoiced frames or jumps over 0.8 semitones, trim 0.1 s from each end, and need at least 0.6 s. Then a quadratic detrend, the 3.5–9 Hz band, and width = 2√2 × the band's standard deviation. The live meter applies this to the trailing 1 s.

## Audio session

- One shared `PianoSamplePlayer` engine serves Practice and Sing, and owns session switching: it stops the engine, applies the session, rewires to the hardware format, and restarts. Practice uses `.playback` with mix-with-others. Sing uses `.playAndRecord`, `.measurement` mode, default-to-speaker, and A2DP. Hands-free Bluetooth is excluded because it would swap in a narrowband headset mic.
- The piano restarts its engine after configuration changes and interruptions, and before every play. The mic runs on its own engine with an explicit, validated tap format and rebuilds itself after a configuration change.

## Files

- Domain: `MIDITrainer/Domain/Singing/` (tracker, wobble meter, grade, recorder, drills, trial plan, sequence)
- Audio: `MIDITrainer/Services/Audio/` (`AudioSessionMode`, `MicrophoneCapture`, `SingAudio`, `PianoSamplePlayer`)
- Persistence: migration 14 `sing_result(id, drill, targetMidi, centerCents, zoneShare, wobbleCents NULL, at)` with an index on `at`, and `SingResultRepository`
- Feature: `MIDITrainer/Features/Sing/`
- Real-data harness: `scripts/sing_check/run.sh <session dir>` compiles the domain code and compares against the spike's numbers. Recordings are never committed.

## Acceptance criteria

- Pure tones read within 1 cent, and 3-cent steps are resolved. A steady tone reads about 0 cents of wobble, and 5.5 Hz, 60-cent vibrato reads 57–60 cents.
- On the 2026-11-07 session, note centers match the spike's Praat figures (25 notes, about +11 median, 28 mean absolute, 48% within 25, 92% within 50). Voice wobble reads about 32 cents at about 5 Hz, and the piano reads about 0.
- No frame is graded while the reference plays through the speaker.
- Practice playback and MIDI work after switching to Sing and back, in both directions.
- The microphone usage string is present in Debug and Release. PRIVACY.md states that audio is analyzed on the device and never recorded or transmitted.
