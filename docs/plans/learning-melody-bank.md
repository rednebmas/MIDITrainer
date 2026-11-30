# Learning Melody Bank

A melody source (`MelodySourceType.learning`, "Learning" in Settings) that serves phrases from
the songs Sam is learning, so he learns them by ear. The deck is kept up to date from outside
the app with an import file; no app build is needed to add or drop a song. Shipped November 2026.

## Behavior

- **True pitch and rhythm.** A phrase is asked where it really sits in the current key: each
  note is a number of semitones from the tonic, in or out of the scale, with its own length in
  beats. Every phrase of a song is measured from the same tonic octave, the one that best
  centres the whole song in the allowed octaves, so excerpts, whole phrases and neighbouring
  phrases keep their real distance from each other. A song wider than the allowed octaves spills
  over instead of being folded.
- **The song's mode names the scale.** Attempts on a major song are stored against the major
  scale and on a minor song against natural minor, whatever scale is chosen in Settings, so the
  degree statistics stay meaningful. A note outside that scale has no degree.
- **Its own queue and schedule.** Learning never touches the mistake queue or the fragment
  queue, and the Question Mode setting does not apply to it.
- **An empty deck plays random melodies**, the same fallback the bundled libraries use when no
  phrase fits.

## From excerpts to the whole phrase

A phrase is learned in chunks no longer than the maximum of the melody-length setting, cut as
evenly as possible (14 notes with a maximum of 6 become 5, 5 and 4).

1. The first chunk is asked alone.
2. Each later chunk is asked alone, then joined to everything before it.
3. The run from the first note grows this way until it is the whole phrase.

So a 14-note phrase is asked as notes 1-5, 6-10, 1-10, 11-14, then 1-14. A phrase that fits
the length setting is asked whole from the start. A step counts as passed when the first
playthrough has no wrong note; a missed step is asked again, unchanged, until it is passed.
Changing the length setting part-way keeps what has been passed and resizes only the chunks
still to come.

A finished phrase stays in rotation as a whole-phrase review on the same ladder as the other
queues: each pass widens its gap by one clearance unit, a miss narrows it by one (never below
one unit), and it stays finished.

## Which question comes next

Questions alternate between two lanes, so the deck keeps moving however much is waiting:

- **New:** the next step of the first phrase in the deck (songs in file order, phrases by
  `order`) whose next step has not been asked yet. Passing a step makes that phrase's following
  step new, so a phrase is worked through to the end while it is being passed, and a missed
  step lets the deck move on to the next phrase.
- **Waiting:** a missed step, or a finished phrase up for review, once it has waited out its
  gap. The most overdue goes first. A missed step and a newly finished phrase wait one
  clearance unit.

An empty lane gives its turn to the other. With nothing new and nothing due, the phrase closest
to due is asked. While any step in the deck has not been asked, at least every other question
is one of them, whether the earlier ones were passed or missed.

## Queues per melody source

Every melody source has its own queue. A queued mistake belongs to the source in the settings
it was queued with, and a fragment drill belongs to the queue of the melody it came from (one
with no queued melody behind it shows under every source). Switching source keeps the other
sources' queues and hides them until that source is chosen again, and clearing the queue
clears only the current source's. The schedulers decide exactly as before; they are only handed
their own source's rows. All queues age on the one shared question clock, so questions answered
under one source count toward the waits of the others.

## Import file

The deck is replaced by pushing a file with `scripts/push-learning-deck.sh` (see below). The
file is JSON, UTF-8:

    { "version": 1,
      "songs": [
        { "id": "silent-night", "title": "Silent Night", "mode": "major",
          "phrases": [
            { "id": "silent-night-01", "order": 1,
              "notes": [ { "semitones": 7, "beats": 1.5 }, { "semitones": 9, "beats": 0.5 } ] } ] } ] }

- `version` is 1.
- `songs` are learned in the order given. `id` and `title` must not be empty, song ids must be
  unique, and a song needs at least one phrase. An empty `songs` list empties the deck.
- `mode` is `major` or `minor`.
- `phrases` are learned by `order`, lowest first. A phrase `id` must be unique across the whole
  file and stay the same from one import to the next: it is what the phrase's progress hangs on.
- `notes` holds 1 to 255 notes. `semitones` is the note's distance from the tonic of the key
  the phrase is asked in, from -48 to 48; it may be negative, above 12, or outside the scale.
  `beats` is the note's length in quarter-note beats and must be above 0. A rest is written by
  lengthening the note before it.

`MIDITrainerTests/learning-deck-sample.json` is a small valid file.

A new import replaces the whole deck. Phrases whose ids are no longer in the file are removed
along with their progress; phrases whose ids remain keep their progress, even if their notes
changed. A phrase that got shorter than what had been passed counts as finished.

## Getting a deck onto the devices

`scripts/push-learning-deck.sh <deck.json> [ipad|iphone]` checks the file with the app's own
reader, then copies it into the app's Documents folder as `learning-deck.json` on that device.
`--check` only checks, `--dry-run` checks and prints the copy command, and `--status` prints
what the app made of the last file.

The app takes a waiting file in at launch and each time it comes to the front, then removes
it and writes `learning-deck-status.json` beside it: `ok`, the time, the number of songs and
phrases, and the reason when the file was refused. A refused file leaves the deck as it was.

A deck is dated by its file's modification time (the push script stamps the copy it sends),
and the newest deck wins on every device. A file that is read late, or read twice, therefore
never replaces a deck written after it. With syncing on, the deck and the progress reach the
other device like the rest of the practice history, so the file is pushed to one device only.

## Data

- `learning_deck` (migration v19): one row per import, the whole deck as JSON with the time its
  file was written. `LearningDeckRepository`.
- `learning_progress` (migration v19): one row per phrase that has been asked, keyed by phrase
  id: the notes passed as one run, the end of the chunk passed alone, the gap in questions, and
  the question-clock reading its wait began at. `LearningProgressRepository`. Two devices can
  each start a phrase before syncing; the row furthest along is read and every row for the
  phrase is written together.
- Both tables sync (`SyncTable.learning`).
- A learning question is stored like any other: a `melody_sequence` row with its notes and
  attempts. Its `sourceId` is `learning:<phrase id>:<first note index>:<note count>` and its
  `sourceName` reads "Song, phrase 2, notes 1-4 of 7". Its seed is 48 bits of a hash of the
  phrase id followed by the first note index and the note count (`LearningSeed`), so a seed
  means the same excerpt however the deck around it changes.
- Learning seeds are left out of the Weakness Focused mode's candidates for other sources.

## Acceptance criteria

- Selecting Learning with a deck in place asks deck phrases at the pitches and note lengths in
  the file, transposed to the current key.
- Passing steps walks a phrase from its first chunk to the whole phrase; a missed step returns
  after one clearance unit while later phrases are introduced.
- With any amount waiting, an unasked step is served at least every other question.
- Importing a file that drops a song removes its phrases and their progress and keeps the rest.
- Switching between Learning and another source leaves both queues as they were.
- A deck imported on one device is asked on the other after a sync.
