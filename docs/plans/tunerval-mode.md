# Tunerval mode

A Tunerval tab that ports Sam's college app [Tunerval](https://github.com/rednebmas/Tunerval): two notes play, and Sam judges whether the second is flat, in tune, or sharp for the named interval. Answers are taps on screen; MIDI input is never read.

## Behavior

- **Question:** a reference note is drawn uniformly from the note range (default A4–A5). The question note is the chosen interval above or below it, either exactly in tune or off by the interval's current difficulty in cents. Flat, in tune, and sharp are equally likely.
- **Masking cues:** each note's length is the base length (default 0.65 s) plus a uniform variation of ± half the variation setting (default 0.3 s), with a 0.1 s minimum. One of the two notes, chosen at random, gets a loudness between 0.6 and 1.0; the other stays at 1.0.
- **Timing:** the question is picked, then after 1 s the interval name is spoken (if on), then after the clip (or 0.5 s without speech) the reference plays, then the question note plays 0.1 s after the reference ends. Answers count once the reference starts. Time to answer runs from the reference's start.
- **Difficulty:** each interval has its own net-correct count. A correct answer adds one; a wrong one takes one away, never below zero. The difficulty is 100 × 0.965^count cents. An interval's best is the smallest difficulty it reached after a correct answer, starting at 100.
- **Interval choice:** among the selected intervals, each is weighted by its difficulty to the 3.5 power, so weaker intervals come up more. With one interval selected it is always that one.
- **Correct:** "Correct" shows, the difficulty label flips to the new value, a new best pops the best label, and the next question starts 0.75 s later (with the 0.5 s ask delay).
- **Wrong (exactly the original):** the screen flashes red, "Incorrect / Answer: sharp" shows with the answer in bold, the correct button pulses while the other two dim, and "Incorrect" is spoken if speech is on. Replay becomes Next. Until Next, tapping Flat, In Tune, or Sharp plays the reference and then that version of the question note, and each tap counts as a listen after the miss. Next asks a new question right away.
- **Replay:** while answering, plays the reference and question again.
- **Lifetime:** the tab starts asking when it appears and stops on leaving the tab or backgrounding. Any sounding note is stopped and the MIDI pitch bend is reset to center.
- **Daily goal:** a ring shows answers this practice day (4 am rollover) against the Tunerval daily goal (default 25).
- **Colors:** the background is one of the original seven colors, chosen by the number of practice days on which the goal was met. Meeting today's goal animates to the next color.
- **Spoken interval names:** bundled clips ("ascending major third", "unison", "incorrect", and so on) in a custom ElevenLabs voice, not the system voice. They're generated once by `scripts/tunerval_voice/generate.sh` and play through the iPad, even when notes go to MIDI.

## Sound

- **Sine:** a pure sine tone on the shared audio engine (the piano's), with 10 ms ramps so notes don't click. No second engine, and no change to the audio session.
- **MIDI out:** offered when a MIDI output is selected. Each note plays the nearest key, with pitch bend for the remaining cents (always within ±50) sent just before its note-on, on the Practice melody channel at the MIDI output volume × the note's loudness. One channel: the reference's note-off comes before the 0.1 s gap and the question's bend, so a long-release patch may slide slightly in its tail.
- **Bend range:** a setting (default ±2 semitones) that must match the synth patch, because Nords ignore the standard bend-range message. A patch that ignores pitch bend entirely plays every question note in tune.
- If MIDI out is chosen and the output goes away, the tab falls back to sine.

## Settings

A Tunerval settings screen, reachable from the tab's gear and from the Settings tab:

- Intervals: unison, ascending and descending minor 2nd through octave (default unison and ascending major 2nd). At least one stays selected.
- Note range (lowest and highest reference note, C2–C7).
- Note length and variation.
- Speak interval names.
- Daily goal.
- Pitch bend range.

## History

- Every answer is stored the moment it's given, in a `tunerval_answer` table: time, interval, reference note, question offset in cents, correct and given answers, correctness, difficulty, time to answer, both notes' lengths and loudness, note range, sound (sine or MIDI), and listens after a miss (updated on Next or stop).
- Current difficulties and bests are derived by replaying the whole table, so there are no separate counters to drift.
- The Stats tab gets a Tunerval section linking to a history chart:
  - Interval picker: "All intervals average" or any interval with data. Range: Today, Week, Month, All.
  - One interval charts its difficulty per answer. The average is the original's running average: each interval starts at its first difficulty in the range, and every answer updates its interval's latest value.
  - Tapping a point shows the difficulty (and the average and interval for the average), correct or not, time to answer, listens after the miss, and the date.
  - A by-interval list shows each interval's current difficulty, best, and answer count.

## Files

- Domain: `MIDITrainer/Domain/Tunerval/` (answer, difficulty and scoreboard, question and generator, settings, history series, pitch bend).
- Persistence: `TunervalAnswerRepository`, migration 17.
- Services: sine voice and tone players in `MIDITrainer/Services/Audio/`, pitch bend on `MIDIService`.
- Feature: `MIDITrainer/Features/Tunerval/` (model, views, settings, history).
- Resources: `MIDITrainer/Resources/TunervalVoice/`.

## Acceptance criteria

- Seeded generation is deterministic; question pitches, durations, and loudness follow the rules above.
- Difficulty, best, and weighted choice match the original's formulas, derived from stored history.
- The model's flow (correct advances, wrong waits for Next, compare taps count listens, replay, stop resets the bend) is covered by tests with fake players.
- Migration 17 and the repository's queries (save, listens update, today's count, goal days, history window) are covered by tests.
- Pitch bend math is covered by tests (center, ±50 cents, other ranges, clamping).
- Works at iPhone and iPad widths.
