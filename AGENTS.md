# MIDI Trainer

This repo is a SwiftUI iPad app: a MIDI-based piano trainer. The app plays a 1-bar (4/4) melody over MIDI (constrained to a chosen scale/key), then waits for the user to play it back (pitch only). It records detailed mistakes (expected vs guessed scale degree + interval + note index) so we can graph systematic inaccuracies.

## How to work in this repo

## NON-NEGOTIABLE ENGINEERING RULES

- **DRY (CRITICAL):** Search the codebase for existing logic before adding new code. Refactor to share. VIOLATING DRY IS A BUG.
- **Separation of concerns:** Business logic lives in testable models/services, not views. Display-specific concerns (timing, animations, visual state) belong in views, not in models or engines. Models expose source-of-truth state; views decide when and how to reflect it visually.
- **Small, composable units:**
  - Prefer many small types over a few large ones.
  - Keep most functions under ~25 lines.
- **No parameter drilling in SwiftUI:** Pass the model (or relevant ObservableObject) to child views rather than extracting and forwarding individual properties/callbacks. Views should access what they need directly from the model.
- **Simplicity:** When fixing bugs, or refactoring, prefer solutions that delete code over ones that add code without changing functionality. More code is more complexity, not less.
- **No unnecessary comments:** Do not add comments to code unless absolutely necessary. Code should be self-documenting.
- **Determinism:** Sequence generation must support a seed for reproducible tests.
- **Screenshots for Sam:** save every screenshot or recording you show Sam under `~/.miditrainer/screenshots/<task>/` (`<task>` is the worktree's folder name, or a short name in the main checkout) and give him that absolute path. Never give a path inside a worktree, `/tmp`, a build folder or a test-snapshot folder: worktrees are deleted when a task finishes, and Sam often opens the message later, from his phone.

## Game flow rules

- **Melody structure:** 1 bar in 4/4; durations sum to exactly 4 beats. Learning phrases keep their own length and rhythm.
- **Grading:** Pitch/interval correctness only (no rhythmic grading). Octave sensitivity is configurable via `octaveMatters` setting.
- **Input matching:** Do not advance to the next note until the current expected note is played correctly; record every wrong attempt.
- **Input during playback:** User can start playing the sequence as soon as playback begins (no need to wait for playback to finish).
- **Auto-advance on success:** When the user completes a sequence with no errors, wait until all MIDI keys are released, then wait 1 beat, then automatically start the next question.
- **Auto-replay on error:** When the user completes a sequence but made any errors, wait until all MIDI keys are released, then wait 1 beat, then replay the same sequence. Repeat until they get it perfect.
- **MIDI device selection:** Selecting an output device also connects the matching input device (same name) for bidirectional MIDI.
- **Device persistence:** The last selected MIDI device is remembered and auto-selected on app restart.

## Sing mode rules

- **Grade the held note:** center, zone share, and wobble come from the held window only; any octave counts (wrap to ±6 semitones); zone is ±25 cents.
- **Hold to advance:** the next note comes only after the 0.25 s rolling-median center stays in the zone for `singingHoldSeconds` (default 1.0 s), or Sam taps Skip. Time to hold counts from the first sing prompt, including replays.
- **Focus:** while focused, the note repeats. Holds count up without advancing or saving, and there's no silence stop. Never store focus attempts; turning Focus off starts a fresh graded attempt.
- **MIDI keyboard in Sing:** never grade frames while `KeyboardActivity` says keys or the sustain pedal are sounding, including its 0.3 s release tail. Sing only reads the shared `MIDIService`. Practice must ignore note-ons while hidden (`PracticeEngine.acceptsInput`).
- **Skips:** store skips as `outcome = 'skipped'` with null measurements, and keep them out of progress averages.
- **Speaker bleed:** never grade or draw mic frames while the reference plays through the speaker, Replay and Harmony roots included; it stops first. With headphones it may keep sounding, and a Harmony root is re-struck every 2 s. Re-check with `scripts/sing_check/bleed.sh` before changing this.
- **Harmony:** grade the target, never the root. The target stays in the singing range, and the root is derived from it and must be a sampled piano note. Prompts name the interval, not the notes.
- **Wobble:** use `WobbleMeter` (ported from SongCoach's validated `vibrato_check.py`); a plain standard deviation reports false wobble. Check changes with `scripts/sing_check/run.sh`.
- **Audio session:** only `AudioSessionMode` sets the session, and only `PianoSamplePlayer.switchSession` applies it, because the shared piano engine must stop across the switch. Always pass explicit, validated formats to connects and taps.
- **Mic lifetime:** the mic runs only during a drill, and stops on Stop, tab change, backgrounding, or interruption. Silence stops the drill instead of looping the piano.

## Tunerval mode rules

- **Port of Sam's Tunerval app:** keep its formulas: 100 × 0.965^netCorrect cents per interval (floored at zero), best = smallest difficulty after a correct answer, interval choice weighted by cents^3.5. See `docs/plans/tunerval-mode.md`.
- **Taps only:** never read MIDI input in Tunerval.
- **Wrong answers are shown, on purpose:** the red flash, "Answer: sharp", and the pulsing button are what Sam asked for here, unlike Practice.
- **History is the source of truth:** difficulties and bests are replayed from `tunerval_answer`; don't add separate counters.
- **MIDI out:** one channel. Pitch bend goes right before each note-on, and `silence()` must release the note and center the bend on stop, tab change, or losing the output, so the keyboard isn't left detuned.
- **Audio:** the sine and the spoken clips live on the shared `PianoSamplePlayer` engine. Regenerate clips with `scripts/tunerval_voice/generate.sh <voice_id>`.

## Sync rules

- **Opt-in, through Memory Flash:** nothing syncs until Sam turns it on in Settings. History, stats, the queues, the learning deck with its progress, and the melody settings (`PracticeSettingsSnapshot`) sync; every other setting stays per device. Keep `PRIVACY.md` in step with what is uploaded.
- **The server is a dumb list:** Memory Flash `/practice-sync` only orders each account's change batches. It never reads them, so all merging happens in `SyncRepository`.
- **Changed rows are found by triggers:** repositories don't know about syncing. A new synced table goes in `SyncTable.all` (parents first) and gets its `gid` column and triggers from `SyncSchema` in a new migration.
- **Global ids:** `gid` is device number × 2^40 + the row's original id. Never write it by hand, and never send a local row id: columns in `SyncTable.parents` travel as the parent's `gid`.
- **Queue ageing is a shared clock:** each device counts the questions it answers (`sync_meta.ticks`) and syncs that count; the clock is the sum over devices (`SyncSchema.questionClock`). A queued mistake or learning phrase stores the clock reading its wait began at (`waitingSince`), so answering a question never rewrites the queue and every device computes the same `questionsWaited`. A table that stores such a reading goes in `SyncSchema.clockedTables`. Every melody source's queue ages on this one clock. The old `mistake_queue.questionsWaited` column is dead; it stays only so an older build can still open the database.
- **One device number per database per install:** a database that was replaced, restored, or copied to a new device gives its number up (`forgetDeviceIdentity`) and replays the account's changes from the start. Reusing a number would hand out global ids that already exist.
- **Melody settings follow the queue:** a queued seed only regenerates the same melody under the same `PracticeSettingsSnapshot`, so that snapshot syncs through `synced_settings` (newest change wins).
- **Conflicts:** a row changed here and not yet uploaded beats an incoming copy; otherwise the later upload wins.
- **Replacing history is always a choice:** a device with answers of its own never drops them without the alert, and a copy is saved first (`Database.backupBeforeSyncURL`).

## MIDI capture rules

- **For Sam's account only, by Sam's decision:** everything he plays on any MIDI keyboard is recorded in every build, foreground and background, with no switch and no indicator, and uploaded to Memory Flash. How it works, the log format and what is still unproven on a device are in `docs/midi-capture.md`. Keep `PRIVACY.md` in step with what is recorded and uploaded.
- **The server decides who is recorded and the app obeys** (`CapturePermission`). Until Memory Flash has said this account may record, nothing is recorded, stored or uploaded, and no tap exists; a "no" deletes every session file on the device. Never add a way to record without that answer, and never ask the server when no login is stored.
- **Capture is separate from the features:** it reads raw packets from `CoreMIDITap` and `BluetoothMIDILink.packets`, never `noteEvents`, and no feature reads those taps.
- **The app keeps running in the background while the keyboard is in use** (when recording or play-through is on), so anything that reacts to MIDI must not act there. `CoreMIDIAdapter` holds note-ons back from `noteEvents` in the background; only play-through uses `playedNotes`, which is never held back.
- **Starts in `MIDITrainerApp.init`, not in a view:** iOS can relaunch the app in the background with no window when the Bluetooth keyboard sends data.
- **See what is on the device right now:** `scripts/pull-capture-live.sh [ipad|iphone]` copies the sessions still on a device, the one being written included, and lists them. It only reads, needs a development build on the device and the Bash sandbox off, and converts with Memory Flash's `scripts/midi-sessions.sh`.
- **The file is the bookkeeping:** a session in `midi-capture/pending/` has not been confirmed by the server. Delete one only when the server answers with its session id.
- **The log format is read by Memory Flash** (its server and its MIDI-file converter). A change an old reader would get wrong needs a new `format` number in `CaptureSessionFile`.
- **The Simulator proves nothing about the background:** it never suspends an app, has no Bluetooth, and can't see the Mac's MIDI devices. Launch with `MIDI_CAPTURE_DEMO=1` to have a keyboard inside the app play a scale; it is recorded only when logged in to an allowed account on a local Memory Flash.

## Learning source rules

- **What it is:** the Learning melody source asks phrases from the songs Sam is learning. `docs/plans/learning-melody-bank.md` has the progression, the scheduling rule and the import format.
- **The deck comes from outside the app:** `scripts/push-learning-deck.sh` checks a deck file and copies it into the app's Documents folder; the app takes it in at launch and when it comes to the front, and sync carries it to the other device. Never bundle a deck in the app, and never commit a deck of songs under copyright: this repo is public.
- **A new import replaces the deck:** the newest deck, by its file's modification time, wins on every device. Phrases that left lose their progress; phrases whose ids stay keep it. Phrase ids are the only link between a deck and its progress, so they must stay stable.
- **True pitch and rhythm:** a phrase is placed by semitones from the tonic of the current key, on one tonic octave per song, with its own note lengths and any notes outside the scale. Never snap it to the scale, fold it into the allowed octaves, or give it a library rhythm.
- **Seeds name excerpts:** a learning seed is a hash of the phrase id plus the excerpt's first note and length (`LearningSeed`), so it means the same notes after the deck changes. It means nothing to any other melody source.
- **One queue per melody source:** a queued mistake belongs to the source in its `settingsJson`, and a fragment to its parent mistake's source. Switching source must never delete or show another source's queue. Learning keeps its state in `learning_progress` and runs `LearningScheduler` whatever the question mode.
- **New material is never starved:** Learning alternates a new step with a waiting one. Keep that guarantee when changing its scheduling.

## Bug report rules

- **Where reports go:** a shake, or Report a Bug in Settings, posts text and a screenshot to the Switchboard report server (`switchboard/src/server`, Cloud Run `switchboard-reports` in the brain GCP project), which adds a card to this project's Switchboard backlog.
- **Report key:** this repo is public, so never commit the key. `SupportingFiles/Config.xcconfig` reads `SWITCHBOARD_REPORT_KEY` from `~/.config/miditrainer/Secrets.xcconfig`; without it the app builds with bug reporting off. Mint a new key with `scripts/report-server.sh add-key` in the Switchboard repo.
- **Nothing leaves the device unless Sam taps Send.** Keep `PRIVACY.md` in step with what a report contains.
- **Shake needs a real device:** the simulator has no motion sensor, so test the sheet there through Settings.

## Architecture principles (high level)

- **Layering:**
  - Domain types are pure and framework-free (scales, degrees, intervals, sequences, attempts).
  - Services implement orchestration (MIDI I/O, generation, playback scheduling, scoring, persistence).
  - Feature models own observable UI state and call services.
- **Persistence:**
  - Use SQLite with migrations and indexes to support complex stats queries.
  - All DB access goes through repositories (no SQL in Views).
- **Testing:**
  - Unit tests for domain math (scale-degree mapping, interval computation, bar-sum rhythm validation, scoring).
  - Deterministic generator tests (seeded).
  - Lightweight integration tests for migrations + key stats queries.

## Build command

`xcodebuild -project MIDITrainer.xcodeproj -scheme MIDITrainer -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' build` 

Unit tests are slow, so for now just use build to verify correctness.

## Practice history scripts

- **See recent practice and progress:** `scripts/practice-summary.sh --pull` copies the practice DB off Sam's iPad and iPhone, then prints the last days and the week-by-week numbers. `--pull` needs the Bash sandbox off; without it the script reads the existing copies and runs inside the sandbox.
- **Copies:** `scripts/pull-practice-db.sh [ipad|iphone]` only reads from the device, and a failed pull keeps the previous copy. They live in `~/Library/Application Support/piano-coach/`.
- **Any analysis script:** `scripts/venv-python.sh <script.py> …` runs it with `scripts/requirements.txt` installed. The first run builds `~/.miditrainer/venv` and needs the network.
- **Tests:** `scripts/test-scripts.sh`.
- **Not in the DB:** the Practice question mode and the octave setting (both UserDefaults), anything from the Cards tab, and Sing attempts made in Focus or ended by silence. A sequence with no seed is an Adaptive interval drill; no other mode makes one. A sequence whose `sourceId` starts with `learning:` is a Learning phrase excerpt (`learning:<phrase id>:<first note index>:<note count>`); the scripts count it with the real-song melodies.
- **Progress numbers:** compare first guesses only and correct for the material (`scripts/difficulty_adjustment.py`). Raw accuracy moves with what the mistake queue re-serves.

## Definition of “done” for a milestone

- Plan acceptance criteria are met.
- Plans must not contain code. They may include file names, schemas, and acceptance criteria.
- Core business logic has tests where appropriate.
- No obvious duplication; responsibilities are cleanly split.
