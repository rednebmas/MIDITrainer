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
- **Fix what your own checks show.** When a screenshot, recording or other check of your change shows something Sam would likely call wrong (clipping, overlap, misalignment, a broken dark or light look, cut-off text, or anything that contradicts what he asked for), it is a bug in the change: fix it and check again before reporting. Never hand it back as an optional follow-up. Before choosing a layout rule, try it on the real data and the hard cases, not only the easiest screen.

## Game flow rules

- **Melody structure:** 1 bar in 4/4; durations sum to exactly 4 beats. Learning phrases keep their own length and rhythm.
- **Octaves mean the same part of the keyboard in every key:** an allowed octave is counted up from the tonic nearest that octave's C (`Key.tonic(octave:)`), so keys G to B count from the tonic below C and no key's range is more than a tritone from C's. Sam asked for this after octaves 3 to 5 in A ran from A3 to G♯6. Generated melodies, queued fragments and Learning placement all place notes through that one function, so a seed stays the same melody in every key. Never place a tonic any other way.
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
- **MIDI keyboard in Sing:** never grade frames while `KeyboardActivity` says keys or the sustain pedal are sounding, including its 0.3 s release tail. Sing only reads the shared `MIDIService`. Practice must ignore note-ons while hidden (`PracticeEngine.acceptsInput`): hidden means its tab isn't the selected one, never `onAppear`/`onDisappear`, which missed an app relaunched onto a lesson and let Practice answer questions behind it.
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

## Audio rules

- **iOS takes the sound away, and it must come back by itself.** Dictating into a text field interrupts the app's audio, and Sam dictates his bug reports; a call, Siri or an alarm does the same. `PianoAudioEngine` stops the engine when an interruption begins, starts it when it ends, and never starts it while one lasts. Every sound makes sure the engine is running before it plays (`ensureRunning`). The speaker click does that as each run of clicks begins (`ClickSink.wake`), because a click is handed over off the main thread.
- **A player survives a restart only because the engine stops it.** An `AVAudioPlayerNode` that was playing when the engine stopped goes on saying it is, and plays nothing more until it is stopped and started. `PianoAudioEngine.start` stops every player attached through `PianoSamplePlayer.attach`, so attach players there, and start one with `play()` whenever `isPlaying` is false.
- **The audio log says what happened.** `AudioLog` keeps a file on the device (`Application Support/audio-log.txt`, never uploaded): each engine start, with the error if it failed; each interruption and route change; where the sound was going and how loud; and for each run of clicks whether they reached the speaker, were dropped, or were scheduled and never played. `scripts/pull-audio-log.sh [ipad|iphone]` prints it, and needs the Bash sandbox off. Read it before anything else when Sam says a sound was missing. Anything new the engine does gets a line there, not a `print`.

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

## Lessons rules

- **What it is:** the Lessons tab shows Sam's nightly piano lessons as interactive PDFs that listen to his playing. His decisions are in `~/code/brain/tasks/miditrainer-lessons-tab.md`, the mockup he approved is beside it in `piano/build/lessons-mockup/`, and how the app side works is in `docs/lessons.md`.
- **The bundle format belongs to the piano coach** (`~/code/brain/piano/lesson-bundle.md`). The app reads it and never writes it. Change the format there, with `bundle.py`, never only here.
- **The page is the PDF, drawn as vector** (`LessonCanvas`). Never show the page he reads as an image. Sizes on the page are the mockup's numbers on a 1024-point page, times the page's scale (`LessonPageLayout`).
- **A page too tall for the screen** (landscape) scrolls under a finger, and a step on or back (an edge tap or a swipe) shows the next part of that page before it turns to the next page (`LessonWindow`). UIKit asks the page's view about the scroll view's drag too (`gestureRecognizerShouldBegin`); refuse only the page's own drag there, or the page stops scrolling.
- **Bars on repeat are marked with repeat signs and a spotlight** (`RepeatSign`, `BarSelection.spotlight`): a sign where they begin and one where they end, and the rest of the page dimmed around them, from the moment a drag or a long press picks the first bar for as long as they repeat. The timers and the other sections' buttons dim with the page; only the button of the section on repeat stays bright. Nothing is drawn along the staves: Sam chose this over a highlight box, whose edges he read as more staff lines. Each bar joining or leaving them under his finger is a haptic tick. The pill that names them, plays them and lets them go is at the top of the screen (`RepeatPillView`), never on the music, where it covered the chords of the line below.
- **The button of the section on repeat stands beside the bars.** While bars repeat, their section's play button, with its tempo and dots, is in the margin of the first line of them on the page showing (`BarSelection.anchor`). It glides there and back and never jumps. Sam asked for this after the page scrolled to the bars he had on repeat and left the button, on the section's first line, off the screen. It is the section's own button moved, never a second one. A step that borrows a score's bars keeps its button at its line of text, because the score's own button stands beside that music.
- **A lesson opens where he left it.** The page, how far down it he had scrolled, and the bars on repeat are saved for each lesson the moment they change (`LessonPlace`, `LessonBook.keep`), never only when the lesson closes: the app can be killed with no warning. An app that was closed on a lesson opens on that lesson again, already up, with the Lessons list behind it for the back button (`LessonLibrary.showing`). Going back to the list is remembered too. All of this stays on the device.
- **A timer is full size, with its time under its button.** Sam asked for the time under the button in place of a one-line form, and then for room in the sheet in place of the small timers that fit between adjacent step lines. So the room is the coach's to leave: the bundle format gives every timer 30 points before the next button (`lesson-bundle.md`, "A timer"), and `bundle.py` refuses a lesson that doesn't. Never bring back a smaller timer for a crowded sheet; fix the sheet. Timers on a page look alike: the suggested time shows under all of them or none (under all only when each has one and the room for it, `LessonPageLayout.showsSuggestedTime`), and where the page itself is too small for the sheet's room (an iPhone in portrait) they all shrink by the same amount (`LessonPageLayout.fit`).
- **In the dark the sheet is inverted:** Sam often plays at night. In the system's dark appearance the page is drawn white on black and played notes stay green (`LessonCanvas`); page pictures invert the same way (`sheetColors()`). Every color in the Lessons views comes from `LessonInk`, which holds a light and a dark value. Never give a lesson view a fixed black or white.
- **Play always listens.** There is no play that does not listen. Play gives one bar of count-in, then the section loops in time with no gap.
- **His first notes are the start.** Until he comes in, after the count-in or after a time through in which he played nothing, the loop waits a bar at a time (`TimedJudge`). Once he is in it never waits: a bar he misses stays missed, because he is training himself to keep going.
- **Playing the start again starts it again, and never by accident.** After a bar in which he missed a note or played nothing, the section's first notes, all of them (a grace note aside), struck in their place in a bar where they are not written, make that bar the first (`TimedJudge.startAgain`), at once. Sam chose this over a bar of silence first, which would cost him a bar after every mistake. That holds through the second bar of what he is playing, the whole section or the bars on repeat. From the third bar on it also takes a bar in which he struck nothing just before: Sam decided this on 2026-12-01, after a single low G that the tune also opens on sent him from bar 15 of 16 back to the top. He would sooner have a start he meant not followed, deep in, than be thrown back once. So never loosen it: one key of an opening chord is only a wrong note, the first notes where they are written again are that bar and so is every key after them, and after a bar he played right the same keys are only wrong notes. The run he left is no pass, as with the click off.
- **The page turns by itself while he plays**, and he sets how early (`LessonSettings.pageTurnLead`, Settings): that many beats before the music reaches the next page when playing to the click, 1 until he chooses, and never before the music starts. With the click off it turns once the last note on the page is played. Scrolling to a new line within a page is separate and keeps its own lead of one beat (`TimedJudge`).
- **Lesson keys are not notes.** Keys of his keyboard, chosen in Settings (`LessonSettings.fasterKey`, `slowerKey`, `playKey`), work while a lesson is open. Faster and slower change the tempo of the section he is on, exactly as the buttons on the page do. The play key stops whatever is playing, else starts the bars on repeat, else the section he last played (`LessonPageModel.togglePlaying`). One key does one job. They are taken out before the listening hears them (`LessonPageModel.live`), so they are never judged.
- **Covered beats make him read ahead, and he sets how many.** A section whose bundle gives it `hide` and `columns` has beats covered while it plays, counting from the one the music is on (`SectionPlayer.covered`, drawn by `LessonCanvas`). Sam asked for this so that he has to read a note before he reaches it, with levels that keep adding beats up to two full bars. The bundle's `hide` is only where the number starts: he changes it himself in the section's tempo panel, a beat at a time, from none to two full bars, for that section only (`LessonBook.covered`). Never take the setting away, cap it lower, or make one section's number change another's. Nothing is covered until he comes in, and nothing while a section is not playing. The cover never changes what counts: the verifier judges the notes under it as always.
- **Only right notes are marked.** A wrong or late note is left as it is. Nothing ever stops or restarts at a mistake, and nothing is ever locked: no section or lesson waits on another.
- **A right note's accidental and stem turn green with it.** Sam asked for this after a D sharp he played right turned green and its sharp sign did not. An accidental turns with its note. A stem, and its flag, turns only once every note on it is green, so a green stem means the whole chord was right; until then it keeps its own color, even beside a green head. Where each one is comes from the bundle's `marks` (`LessonMark`, `LessonGreen`), which the coach's engraving writes. A lesson written before them colors note heads only.
- **Verifiers decide what counts.** `written-notes` is built in, and its script in the brain (`piano/verifiers/written-notes.js`) is its definition: for the same take the Swift must give the same result. `LessonVerifierTests` holds the takes of the brain's `test_verifiers.py` and runs the script beside the Swift; add a take there when the script changes. Verifiers shipped in a bundle run in JavaScriptCore with nothing of the app exposed to them.
- **Passes:** a pass is clean when its share reaches the section's. The dots count clean passes at the tempo he is on and, where he reads ahead, with the number of beats covered he is on, so changing either changes the dots, and every pass stays in `lesson_result`. Bars on repeat never count. A time through in which he played nothing is not a pass: the last notes of the pass before it, struck ahead of its first beat, are not keys of it (`TimedJudge.hasPlayed`), so sitting one out never empties a streak he earned.
- **Bars on repeat and runs he left are kept for the coach, and count for nothing.** Every pass on bars on repeat, and every time through he leaves before its end (by playing the start again, by going back to the top with the click off, or by stopping partway), is stored and sent to Memory Flash as a partial pass (`PartialPass`): the pass's numbers, the bars on repeat, and the bar he left it at. Sam asked for this after a night of looping bars 1 to 16 left the coach nothing to read. None of it shows on the page: no dot, no tempo, and a run he left does not touch the streak. A partial pass is a `pass` result whose body is not a `LessonPass`, because results sync to his other device, which can be on an older build: never store one in a shape `LessonResult.pass` can read, and never give a result a new `kind`, which an older build cannot decode and Memory Flash refuses.
- **A streak of clean passes gets a chime and a toast.** Sam asked for this after he played bars on repeat clean a few times and nothing told him so. Clean passes in a row are counted from each press of play, bars on repeat included (`CleanStreak`). Each time the count reaches the number he set in Settings (`LessonSettings.streakGoal`: 3 until he chooses, 0 for never), and again at every that many more, the chime plays from this device and a toast shows the count for a few seconds; on bars on repeat their repeat signs turn green for as long. Both come the moment he plays the last notes, never at the end of the bar: Sam asked for this, so a pass to the click ends when its last written notes turn green (`TimedJudge`), and with the loop only when they don't. A pass that falls short starts the count again and shows nothing. While bars repeat, the section's dots show the streak instead of its passes (`LessonPageModel.dots`), one dot for each of that number, filling as he plays them clean and green when full: Sam asked for this so he can see how close he is. A streak is never stored and changes no pass.
- **There is one chime, and it is in the music's key.** Sam decided: one completion sound, a rising run, and never a setting. He asked for it in the key and octave of the music being played, so the run is on the chord the written notes of the bars being played dwell on (`LessonChord`: the lesson does not say its key) and in their octave (`LessonChime`), no lower than middle C, where this device's speaker would lose it under his own playing. The clips are made by `scripts/lesson_chimes/generate.py`; never put someone else's recording in this public repo.
- **A key's time is when it was struck:** judge timing from `TimedNoteSource.timedNotes` (the CoreMIDI packet's time placed by `PacketClock`, or the keyboard's own clock on the app's own Bluetooth link, `BLEMIDIClock`), never from when the main thread got to it. `BLEMIDIClock` follows Memory Flash's `bleClock.ts`; keep the two the same.
- **Never trust where CoreMIDI's clock sits, only its spacing.** For a Bluetooth keyboard CoreMIDI's packet times drift: on Sam's they were 6 ms before the packets arrived when it connected and 230 ms before three hours later, so every key he played on the click looked far too early and nothing turned green. `PacketClock` keeps the packet times' spacing and moves them up by the smallest gap between a packet's time and its arrival. Sam decided how long a gap is remembered: it is trusted less as it ages and dropped after three minutes, so after one of his long breaks the first key is measured by itself (at most the 20 ms or so the air held it up). To see what the judge really showed for one of his runs, replay the capture's `coremidi` lines through `PacketClock`, never the `ble` lines: his keyboard is heard through CoreMIDI.
- **The click never waits on the screen:** `Metronome` runs on its own queue. The count-in clicks every beat whatever beats are silenced. Stopping a run silences the click.
- **Time played is time at the keys:** keys with a lesson open, tempo keys left out, in runs that a rest of 4 s or more ends, the rest not counted (`PlayedRuns`). It is kept apart from time with a section playing or the lesson open, and goes to Memory Flash as `time` results with their own `targetKind` (`played`, `open`). Free play is everything played while no section plays: there is no separate row for keys outside a timer.
- **Results go to Memory Flash by themselves** (`LessonResultsSync`, `/lessons/results`), not through practice sync, and only when a login is stored. Keep `PRIVACY.md` in step with what a result holds.
- **No model API, ever.** "Ask Claude" posts to Switchboard with the lesson key, which files the message on the brain project. The text starts with `/piano`, which is what sends it to the piano coach. Nothing is sent unless he taps send.
- **The demo player is not Sam:** `LessonDemo` (debug builds) plays a lesson by itself. Its passes go to a scratch database and its keys never pass through CoreMIDI on a real device, so they reach neither his lesson history nor MIDI capture. Keep it that way.
- **The lesson link:** `https://mflash-api.riker.tech/lessons/open/<date>` is a page that hands over to `miditrainer://lesson/<date>`, which the app opens (`LessonLink`). The app does not claim that address as a universal link, on purpose: Associated Domains needs an explicit provisioning profile, and the development build on Sam's iPad is signed with the team's wildcard profile under another App ID prefix. A build signed any other way cannot be installed over it without deleting the app and its practice history, and an archive that needs an explicit profile leaves one on this Mac that the next iPad build would pick up. Never add an entitlement that a wildcard profile can't carry, and never sign a Debug build with the App Store Connect key.

## Bug report rules

- **Where reports go:** a shake, or Report a Bug in Settings, posts text and a screenshot to the Switchboard report server (`switchboard/src/server`, Cloud Run `switchboard-reports` in the brain GCP project), which adds a card to this project's Switchboard backlog.
- **Report key:** this repo is public, so never commit a key. `SupportingFiles/Config.xcconfig` reads `SWITCHBOARD_REPORT_KEY` from `~/.config/miditrainer/Secrets.xcconfig`; without it the app builds with bug reporting off. `SWITCHBOARD_LESSON_KEY` beside it is the key for the lesson page's "Ask Claude" box, and files under the brain project. Mint a new key with `scripts/report-server.sh add-key <project> <reporter>` in the Switchboard repo.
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
