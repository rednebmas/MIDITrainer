# Lessons

The Lessons tab shows Sam's nightly piano lessons as interactive PDFs that listen to his playing. What he decided about it is in `~/code/brain/tasks/miditrainer-lessons-tab.md`; the rules that must hold are in `AGENTS.md`. This file says how the app side works.

## Where a lesson comes from

The piano coach in the brain repo writes each lesson as a bundle: `lesson.pdf`, `lesson.json` (where every note, bar, play button and timer sits on the page, with each section's tempo, requirement, timing window and verifier), and any verifier scripts. The format is `~/code/brain/piano/lesson-bundle.md` and belongs to the coach. To change it, change that file and `piano/scripts/bundle.py` together in the brain.

Bundles reach the app through Memory Flash (`~/code/memoryflash/docs/lessons.md`):

- `scripts/lesson-bundles.sh <email> <folder>` in the Memory Flash repo uploads bundles for an account, `--list` shows what is stored and `--remove <id>` deletes one.
- `LessonLibrary` asks `GET /lessons` when the tab opens and when the app comes to the front, downloads any lesson whose hash changed, and drops lessons the server no longer lists. It asks nothing when no Memory Flash login is stored.
- `LessonStore` keeps each lesson in `Application Support/Lessons/<id>/`, so lessons open with no network.

## The page

- `LessonCanvas` draws the page from the PDF as vector. The notes he has played are a green layer over it with a screen blend, which turns black note heads green and leaves the white of the page alone.
- In the system's dark appearance the page is drawn black on white and then turned inside out, so the sheet is white on black. The green layer then uses a multiply blend, which turns the white note heads green and leaves the black alone.
- Everything on the page is placed from the bundle's fractions by `LessonPageLayout`. The mockup was drawn on a page 1024 points wide, so sizes are its numbers times the page's scale. A section whose next neighbor down is closer than a full stack takes a smaller form (`MarginStack.Tight`): its tempo and dots go beside a smaller button on one line, which has to fit between the screen's edge and the anchor.
- A timer is a full-size button with its time under it (`TimerStackView`). That takes 50 points of this page from its anchor to the next button, and the bundle format has the sheet leave it under every timer: 30 points of a letter page, which the coach's `bundle.py` checks. Timers on a page look alike. The suggested time ("of 15:00") goes under them only when every timer on the page has the room of a full stack, which in practice is a lesson with one timer. Where the page is too small for the sheet's room, as on an iPhone in portrait where the buttons are kept big enough to press, the page's timers all shrink by the same amount, the one that fits the tightest of them (`LessonPageLayout.fit`).
- A tap on either edge steps on or back, a tap in the middle shows the controls, and a sideways drag that starts on a bar picks out bars to repeat. A sideways drag that starts anywhere else steps on or back too.
- Bars on repeat are marked with a repeat sign at each end (`RepeatSign`), drawn in blue over the page: a thin bar on the bar line, a thick bar outside it, and two dots on the top and the bottom staff. Around them the rest of the page is dimmed (`BarSelectionView`), from the moment a drag picks the first bar for as long as they repeat. The timers and the other sections' buttons are under the dimming and the button of the section on repeat is above it (`LessonSheetView`), so only that button stays bright. The bright window of each line is that line of music and nothing of the next (`BarSelection.spotlight`, `LessonLines`): below its staves it ends just under its own lowest notes, and above them it reaches up to where the line before it ends, so its chord symbols and any label that opens it, such as "Major section", are lit, and the windows of adjacent lines join. The first line on a page reaches up by the section's space between lines, and music on one line a staff and a half. Each bar that joins or leaves them during the drag is a selection haptic (`LessonCanvasView`). A staff's height comes from the note heads (`LessonSection.staffHeight`), because a bar's rect covers every staff of its line, so a middle staff of three gets no dots. A sign that opens a line stands just before the staff, clear of the clef. While nothing plays, a pill at the top right names the bars, plays them and lets them go (`RepeatPillView`).
- While a section plays, the page turns by itself (`RunJudge.page(at:)`). To the click, it turns `LessonSettings.pageTurnLead` beats before the music reaches the next page, and back to the first page that long before the loop comes round: 1 beat until he chooses another in Settings ("Lesson page turns", 0 to 8), and never before the music starts. With the click off it turns once he has played the last note on the page. Scrolling to a new line on a tall page (`RunJudge.bar(at:)`) is separate, and leads by one beat whatever the page turn is set to.
- A page too tall for the screen (landscape) scrolls under a finger. A step there shows the next part of the page, keeping a little of what was showing (`LessonWindow`), and turns the page only at its end. Stepping back onto a page lands at its end. While something plays, the page scrolls to the line being played; music that fits on the screen, such as bars on repeat across a line break, is shown whole and held still (`LessonWindow.top`).

## Where he left off

- `LessonPlace` is the page, the bars on repeat and how far down a tall page he had scrolled (a share of the page's height, so it holds when the screen turns). `LessonPageModel` hands it to `LessonBook.keep` each time the page or the bars change, and once a scroll has stayed still for 0.3 s; it is one row for each lesson in `lesson_place`. Nothing waits for the lesson to close, so an app killed under him loses nothing.
- A lesson opens on its place (`LessonBook.place`), whether he came from the list or the app was closed. A lesson that came again with fewer pages or other bars opens on what it still has (`LessonPlace.fitted`).
- `LessonLibrary.showing`, the lesson on screen, is kept in UserDefaults. A launch that finds one starts on the Lessons tab (`ContentView`) with that lesson already up: `LessonsView` turns animation off for its first appearance, so the lesson does not slide up over the list. Back takes him to the list, and that is remembered as no lesson open.
- None of this is uploaded or synced. A demo run (`LessonDemo`) keeps its place in its scratch database, so it does not move his.

## Listening

- `SectionPlayer` runs one section: it starts the click, takes keys from `TimedNoteSource.timedNotes`, and asks a `RunJudge` what is green and when a pass has ended.
- With the click on, `TimedJudge` works on the grid of `LessonLoop`: one bar of count-in, then the section over and over with no gap. A key belongs to the pass whose time it falls in; a key just before the One also counts for the pass it leads into. A pass ends the moment the last written notes of its time through are green, so its streak chime and its dot come as he plays them, not a beat or more later; when they are not, it ends when the loop comes round. The notes stay green until the loop comes round either way. A time through with no keys is not a pass.
- His first notes are the start. Until he comes in, after the count-in or after a time through in which he played nothing, `TimedJudge` moves the loop on by each whole bar that goes by, so the pass begins on the bar he came in on and the page stays on the first bar. A key struck anywhere in the first bar leaves the loop where it is. Once he is in, the loop never waits. The click is not restarted: it is the same in every bar.
- Playing the start again starts the music again, with no wait. When a key is struck once he is in, `TimedJudge.startAgain` asks three things: did he miss a note in the bar before (wrong, late or not played), does the key count for nothing where the music is, and would it be one of the section's first notes if the bar it falls in were the first. If all three, the loop moves so that this bar is the first, and the run he left is dropped and is not a pass, as when he goes back to the top with the click off. So bar 3 of a tune that opens as bar 1 does is still bar 3, and after a bar he played right the first note again is only a wrong note. The verifier answers both questions about what counts, with that key by itself.
- With the click off, `OrderedJudge` uses only the order of the keys (`OrderedPassTracker`): a pass ends when he reaches the last written notes, and going back to the top drops the run he abandoned.
- Three keys of the keyboard can be given jobs in Settings ("Lesson keys": tap Set, then press the key). With a lesson open, a press of Faster or Slower moves the tempo of the section he is on by `LessonPageModel.tempoStep`, the same as the buttons in the tempo panel: the section playing, else the one he last touched. A press of Play / Stop stops whatever is playing, the click by itself included; otherwise it starts the bars on repeat, or with none the section he last played (`LessonPageModel.togglePlaying`). `LessonPageModel.live` splits the keyboard's keys in two: the lesson keys go to their jobs (`LessonSettings.action(ofKey:)`), and everything else goes to the listening.
- A section can have him read ahead: the bundle gives it `hide`, a number of beats, and `columns`, the part of the page each beat takes up. How many beats are covered is his to set, for that section only: the number starts at `hide`, the tempo panel has a row that raises or lowers it a beat at a time, from none to two full bars (`LessonSection.mostCovered`), and `LessonBook.covered` remembers it with the section's tempo and click (`lesson_section_state.covered`, NULL until he changes it, so a section he never touched follows the bundle). Changing it while the section plays starts the run again, and the panel stays open. While it plays, `SectionPlayer.covered` holds the columns of the beat the music is on (`RunJudge.beat`) and of the ones after it, as many as he has set (`Run.beatsCovered`), going round to the first when the section or the bars on repeat start again, and `LessonCanvas` lays a card over them (`LessonCover`), one card for each run of covered beats along a line. So he has to have read a note before he gets to it. Nothing is covered until he comes in. With the click off the music is on the next note he has to play, so the card moves when he plays. A card hides the page and nothing else: the notes under it are judged as always and are green when it moves on. The run pill at the top says how many beats are covered.
- What counts is decided by the section's verifier (`LessonVerifiers`): `WrittenNotesVerifier` in Swift, or a script from the bundle run by `ScriptVerifier` in JavaScriptCore.
- Key times: a CoreMIDI packet carries its own time, and a key on the app's own Bluetooth link is placed by the keyboard's own clock (`BLEMIDIClock`), so a busy main thread or a late packet does not make a note late.
- CoreMIDI's times are used for their spacing only (`PacketClock`, one for each source in `CoreMIDIAdapter`). For a Bluetooth keyboard they drift away from the host clock, about 2 ms a minute on Sam's MD-BT01, until every key is outside the timing window. A packet cannot arrive before it was sent, so the smallest gap between a packet's time and its arrival says how far CoreMIDI's clock is behind, and each time is moved up by that. A gap counts for 0.1 ms more for every second of its age, so a fresh one wins over an old one, and it is forgotten after three minutes: the next packet is then measured by itself, and can be late by however long the air held it up. A time that is not behind its arrival (the demo keyboard sends its a little ahead) is left as it is. Sam's keyboard is heard through CoreMIDI (its "MD-BT01 Bluetooth" source is the input that is connected), even while the app's own link to it is open, so this is the path his lessons are judged on.
- `Metronome` plays a `ClickTrack` on its own queue through a `ClickSink`: `MIDIClickSink` (notes to the keyboard, sent 8 ms early for Bluetooth) or `SpeakerClickSink` (this device's speaker, each click placed on its sample).

## Time played

The time pill at the top of the controls shows how long he has played tonight against the lesson's minutes, and opens the time panel (`LessonTimePanel`): time played on the lesson in all, a bar for each section and one for free play, and a bar for each night with the time the lesson was open under its date. The Lessons tab shows the time played across every lesson beside its title, and each lesson's time over the picture of its first page (`LessonPlayTotals`, `LessonPlayBadge`).

- Played time is the keys he strikes with the lesson open, tempo keys left out, gathered into runs (`PlayedRuns`): a key less than 4 s after the one before stays in the run, and a longer gap ends it and is not counted. A run belongs to the section playing when its keys were struck, or to free play (`LessonPlayTime.freePlay`) when none was. Key times come from `TimedNoteSource.timedNotes`.
- Open time is a stretch from when the lesson is on the screen until it closes or the app goes to the background.
- A night runs until 4 AM, so playing past midnight stays on the same night (`LessonPlayTime.night`).
- Both are kept as `time` results: a run of playing has `targetKind` `played` and the section or `free-play` as its target, and the lesson being open has `open` and the target `lesson`. Time with a section playing or a timer running keeps `section` and `timer`, and only those count for `LessonBook.seconds(on:)`. An older build cannot read the new kinds and leaves them out.

## Results

`LessonBook` keeps each pass and each stretch of time in `lesson_result` (`LessonHistoryRepository`), and the tempo and click choice per section in `lesson_section_state`. `LessonResultsSync` posts results to Memory Flash `/lessons/results` and takes in the other device's, so both devices show the same dots. The coach reads them with `scripts/lesson-results.sh <email>` in the Memory Flash repo.

Each run of playing and each time the lesson was open is a result too (see Time played).

A pass records: tempo, click on or off, share, clean or not, how far his notes typically landed from the click (`offMs`, and signed in `leadMs`), the bars he missed, the metronome's settings, and, in a section that has him read ahead, how many beats were covered (`covered`, 0 when he had set none; left out everywhere else). The dots count clean passes at the tempo and with the number covered he is on (`LessonPass.isClean`).

## Streaks

`LessonPageModel` counts the clean passes in a row since he pressed play (`CleanStreak`), for a whole section and for bars on repeat alike. A pass is clean by the same rule as a dot: its share reaches the section's. A pass that falls short puts the count back to zero. A time through in which he played nothing is not a pass, so it changes nothing.

Each time the count reaches the number he set, and again at every that many more (3, 6, 9), the model plays the chime (`LessonChimePlayer`, a clip on the shared piano engine through `ClipPlayer`) and publishes the streak (`LessonPageModel.streak`). `StreakToast` shows it at the bottom of the page for three seconds, and when it was played on the bars on repeat their repeat signs turn the green of a played note for the same three seconds (`BarSelectionView`; the timing is `ShownStreak`, shared by both). Sam asked for both to come the moment he plays the last note, which is why a timed pass ends there. When the same pass also passes the section, the passed card says so and the toast is left out. Nothing about a streak is stored or sent. In Settings, "Lesson streaks" has the number (0 to 10: 3 until he chooses, 0 for no chime).

There is one chime: a rising run up a chord (root, third, fifth, octave). It is not a setting. It is played in the key and octave of the music being played, which the app has to work out, because a lesson does not say what key it is in:

- The chord (`LessonChord`) is read from the written notes of what is playing, the bars on repeat or the whole section. Of the major and minor chords whose three notes are all written there, it is the one whose notes last longest in all. Between equals it is the one built on the lowest of the first notes. So the run is always made of notes he is playing, and for most music it is the home chord. Bars that spell out no chord, such as one repeated note, take the whole section's chord.
- The octave (`LessonChime`) is the one the middle note of those bars is in, kept between middle C and the B two octaves above (`LessonChime.roots`). Lower than that, the run would be lost under his own playing on the device's speaker, so left-hand music in the bass clef gets the run that starts in the octave of middle C.

The clips in `MIDITrainer/Resources/LessonChimes/`, one for each chord the run can be on, are synthesized by `scripts/lesson_chimes/generate.py` (run it with `scripts/venv-python.sh`; it needs ffmpeg), so nobody else's recording is in the repo. Changing the sound means changing that script and rendering them all again.

## Ask Claude

The box in the controls posts to the Switchboard report server with the lesson key (`SWITCHBOARD_LESSON_KEY` in `~/.config/miditrainer/Secrets.xcconfig`), which files the message on the brain project's backlog. The text starts with `/piano`, then the lesson, the page, any bars on repeat and the last pass, then what he typed. Without the key the box is hidden.

## The link

`https://mflash-api.riker.tech/lessons/open/<date>` opens that night's lesson: the page it lands on sends the browser on to `miditrainer://lesson/<date>`, which the app takes (`LessonLink`), after iOS asks whether to open MIDI Trainer. `miditrainer://lesson/<date>` can also be used directly where a link of that kind can be tapped.

Memory Flash also serves an `apple-app-site-association` file for that address, but the app does not claim it. Opening the https link with no page in between would need the Associated Domains entitlement, and that cannot be signed into the build on Sam's iPad (see the last Lessons rule in `AGENTS.md`).

## Checking it with nobody at the piano

Debug builds have a demo player (`LessonDemo`), set by environment variables at launch:

- `LESSON_DEMO=clean` plays every note of whatever section is playing, in time. `sloppy` leaves out bar 2, so passes fall short. `late` comes in two bars after the count-in ends.
- `LESSON_DEMO_PLAY=<section id>` presses play when the lesson opens.
- `LESSON_DEMO_MUTE=1` keeps the click and the streak chime silent.
- `LESSON_DEMO_KEYS=21,21,23` presses those keys a second apart once the lesson has opened, for checking the lesson keys.
- `LESSON_DEMO_KEEP=1` keeps and uploads the demo's passes. Without it they go to a scratch database, so nothing the demo plays reaches Sam's history. Use it only against a local Memory Flash with a test account.

In the Simulator: copy bundle folders into the app's `Library/Application Support/Lessons/`, or run a local Memory Flash (`USE_MEMORY_DB=true`, see its `docs/lessons.md`) and launch with `-CardsAPIURL http://localhost:<port>`. `xcrun simctl openurl <udid> miditrainer://lesson/<date>` opens a lesson.

On the iPad: `xcrun devicectl device process launch --device <udid> --terminate-existing --environment-variables '{"LESSON_DEMO":"clean","LESSON_DEMO_MUTE":"1","LESSON_DEMO_PLAY":"score-1"}' --payload-url miditrainer://lesson/<date> com.sambender.TheMIDITrainer`, then `xcrun devicectl device capture screenshot`.
