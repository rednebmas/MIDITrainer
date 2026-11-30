# Sing mode

A Sing tab that trains Sam to sing the target pitch dead center and to hold it without his unwanted ~5 Hz, ~32-cent vibrato. It uses the iPad's built-in mic and needs no MIDI keyboard.

## Why

Measured from Sam's voice on 2026-11-07 (C, C#, and A major scales against a piano): 92% of 25 note centers were within 50 cents, but only 48% were within 25, with a 28-cent average miss and a +11-cent median. Held notes wobble about 32 cents peak-to-peak at about 5 Hz. He's nearly always on the right note, but off-center and wobbly.

## Behavior

- **Trace:** the sung line breaks at unvoiced frames and at jumps over a semitone, and runs shorter than 3 frames (onset glitches) aren't drawn. Grading still uses every frame.
- **Note flow:** the target plays on the shared piano. Sam sings, and a pitch line scrolls against a ±25-cent green zone. A hold bar fills while the note stays in the zone and shows "Sharp: come down" or "Flat: come up" when it's off. A straightness meter shows live wobble width. The next note comes only once the note has been held, then a result shows the settled center, the share of settled time in the zone, the wobble width, and the time to hold.
- **Hold to advance:** the smoothed center is a rolling median over 0.25 s, so a ~5 Hz vibrato doesn't break it. It must stay within ±25 cents continuously for the hold time: 1.0 s by default, adjustable from 0.5 to 3 s in Settings. Any octave counts: the gap wraps to ±6 semitones. Going out of the zone, or a gap in the voice, resets the bar. The median can drift by up to about 8 cents under Sam's 32-cent, 5 Hz vibrato, so his center must sit within roughly ±17 cents to hold reliably.
- **Time to hold:** measured from the moment Sam is prompted to sing (the end of the reference through the speaker) to the hold's completion. Replays count toward it. Stored with each graded note.
- **Replay:** sounds the target again whenever Sam is prompted to sing. Through the speaker, grading pauses while the piano sounds and resumes after the tail. With headphones, the note just sounds again.
- **Focus:** a toggle at the top right of the screen, filled orange with a lock while on, for repeating one note. While focused:
  - A completed hold neither advances nor saves; the hold bar starts over and a "Held ×N" counter goes up.
  - The mic stays open with no silence stop, and the graph and wobble meter keep showing whatever the mic hears, an instrument included.
  - Replay keeps its speaker-bleed pause. It works in every drill, Harmony included.
  - Turning Focus off starts a fresh, graded attempt on the same note, which then advances as usual. Focus attempts are never stored.
- **MIDI keyboard:** Sing reads the app's one MIDI connection (`MIDIService`) and never sends MIDI or changes it.
  - While any key is down or the sustain pedal (CC64 ≥ 64) is pressed, frames are drawn but not graded. Any partial hold resets, and the hint reads "Keys down: release to be graded".
  - Grading stays suspended for 0.3 s after the last key is up and the pedal is released. A damped piano string dies within about 0.1–0.2 s, and the mic pipeline adds about 60 ms.
  - Sounding notes, including ones held by the pedal, are drawn as a blue "keys" line at their exact pitch. Focus's "Held ×N" counts only holds made with no keys down.
  - With no keyboard connected, nothing changes.
  - Practice ignores note-ons while its tab isn't visible, still tracking releases, so keys played in Sing can't answer, advance, or sound a Practice question.
- **Skip:** moves on from a note. A skipped note is stored as skipped, with no measurements, and is left out of the progress averages.
- **Drills:** chosen from a drop-down menu (no segmented controls).
  - **Random notes:** seeded random notes in range, never the same note twice in a row.
  - **Scales:** up and back down in the Practice key and scale, within range.
  - **Harmony:** the piano sounds a root, and the prompt names only the job, such as "Major 3rd above" under "Sing". The singer holds the target using the same hold, Replay, Skip, and held-part grading.
    - Intervals: minor 3rd, major 3rd, perfect 4th, perfect 5th, minor 6th, major 6th, and octave. An Interval menu offers "Random (common)" (seeded random from that set, the default) or one interval to drill. A Direction menu offers Above (the default), Below, or Above or below.
    - The two menus sit on the Sing screen beside the drill menu, shown only for Harmony and locked while a drill runs. They're changed between runs and aren't persisted, like the drill itself.
    - The target always lies in the singing range, and the root is derived from it. The root may fall outside the singing range but must be a sampled piano note (E2–C6). A direction whose root would leave the piano falls back to the other side, which always fits for intervals up to an octave. Any octave of the target counts, and the target never repeats twice in a row.
    - The graph labels the zone "target", not a note name, and draws a dashed "root" line at the root's true distance: the interval below the zone for "above", and above it for "below". The vertical scale stretches to fit both, with padding. Grading still accepts any octave; the line is display only.
    - A "By interval" section, shown only for Harmony, lists each interval's average miss and average time to hold (held notes only) and its skip rate across all Harmony attempts. A miss over 25 cents or a skip rate over 25% is shown in orange.
  - Held notes and Jumps were merged into Random notes: both drew random notes in range, and Jumps only ruled out steps under a minor third. From memory was removed.
  - Stored rows from retired drills ("held", "jumps", "fromMemory") are kept as they are. The drill column is never decoded back into a drill, and those rows still count in progress.
- **Grading:** once held, the center, in-zone share, and wobble are measured over the held window only (from when the smoothed center entered the zone to the hold's completion), so the slide in doesn't skew them. The wobble needs at least 0.8 s of held frames, so it reads "–" with holds shorter than that. Six seconds with no voice stops the drill with a message instead of looping the piano.
- **Speaker bleed:** through the speaker, the reference (a Harmony root included) plays for 1.5 s and stops, with a 0.15 s tail, before any frame is graded or drawn. With headphones (wired, A2DP, BLE, or HFP outputs), the reference keeps sounding while Sam sings, and a Harmony root is re-struck every 2 s as the sample decays.
  - Measured with `scripts/sing_check/bleed.sh`, which mixed Sam's recorded scales with the app's piano samples as a root (280 trials: 26 sung notes × 7 intervals, above and below where the root is sampled). The tracker followed the voice on 91%, 77%, 57%, and 40% of voiced frames with the voice 12, 6, 0, and −6 dB over the piano.
  - Held centers shifted by up to 3, 5, 9, and 16 cents at those levels. With the root alone and nobody singing, an octave "held" in 12 to 28 of 28 trials, because the root is the target's pitch class.
  - An iPad's speakers sit centimeters from its mics, so a level near 0 dB is the realistic assumption. No real iPad level was measured. The root therefore stops on the speaker.
- **Range:** a Settings "Singing" section sets the lowest and highest note, defaulting to A2–C4 and limited to the sampled piano range E2–C6. The range is stored only once a stepper moves, so the earlier A2–A3 default was never saved on its own. A stored A2–A3 is moved to A2–C4 once, behind a migration flag; any other stored range stays.
- **Screen:** the note to sing is the headline, over one card holding the pitch graph with the hold and wobble meters. Replay, Start or Stop, and Skip are icon buttons with captions pinned under it, so no label can be cut off. The last note's result, the Harmony table and progress are cards below; on a landscape iPad they sit in a side column.
- **Progress:** the Sing screen charts the average absolute miss and the average wobble of graded notes per practice day (4 am rollover), for the last 14 days sung.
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
- Persistence: `sing_result(id, outcome 'graded'|'skipped', drill, targetMidi, centerCents NULL, zoneShare NULL, wobbleCents NULL, secondsToHold NULL, at, intervalSemitones NULL, direction 'above'|'below' NULL)` with an index on `at`. Migration 14 created it, migration 15 rebuilt it so skips can leave the measurements null (keeping existing rows as graded), and migration 16 added the Harmony interval and direction, null for every other row. Read and written through `SingResultRepository`.
- Feature: `MIDITrainer/Features/Sing/` (`SingModel` runs the drill, `SingNoteSession` runs one note with Replay and Skip, and `SingNoteListener` turns frames into an outcome)
- Domain: `HarmonyInterval`, `HarmonyStep`, and `SingPrompt` (target and optional root), with `HarmonyPicker` choosing prompts for `SingDrillSequence`.
- Real-data harness: `scripts/sing_check/run.sh <session dir>` compiles the domain code and compares against the spike's numbers, and reports how many recorded notes reach a 0.5 s and a 1.0 s hold. `scripts/sing_check/bleed.sh <session dir>` measures tracking with a piano root mixed in. Recordings are never committed.

## Acceptance criteria

- Pure tones read within 1 cent, and 3-cent steps are resolved. A steady tone reads about 0 cents of wobble, and 5.5 Hz, 60-cent vibrato reads 57–60 cents.
- On the 2026-11-07 session, note centers match the spike's Praat figures (25 notes, about +11 median, 28 mean absolute, 48% within 25, 92% within 50). Voice wobble reads about 32 cents at about 5 Hz, and the piano reads about 0.
- No frame is graded while the reference plays through the speaker, including during a Replay.
- A 32-cent, 5 Hz vibrato around an in-zone center completes the hold. A center drifting out of the zone resets the hold to zero.
- The drill advances only after the hold completes or Sam taps Skip. Skips are stored but left out of the averages.
- While focused, holds only count up, nothing is saved, and silence never stops the drill. Turning Focus off resumes the graded flow on the same note.
- While a MIDI key or the sustain pedal is down, and for 0.3 s after, nothing is graded and partial holds reset. Held keys are drawn on the graph. Practice ignores keys while hidden.
- A stored A2–A3 range becomes A2–C4 once. Other stored ranges are untouched.
- Practice playback and MIDI work after switching to Sing and back, in both directions.
- The microphone usage string is present in Debug and Release. PRIVACY.md states that audio is analyzed on the device and never recorded or transmitted.
- Harmony targets stay in the singing range, and roots stay on sampled notes. Each direction and interval choice is respected, and sequences are reproducible from the seed.
- In Harmony, singing the root never completes a hold. Any octave of the target does.
- Harmony results store the interval and direction. Rows from before migration 16 stay valid, and the per-interval section excludes other drills.
