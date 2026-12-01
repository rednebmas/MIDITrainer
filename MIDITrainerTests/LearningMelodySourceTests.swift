import XCTest
@testable import MIDITrainer

/// A learning question plays its excerpt at the phrase's real place in the current key, with
/// its real rhythm, in or out of the scale.
final class LearningMelodySourceTests: XCTestCase {
    private let library = LearningLibrary(deck: LearningFixture.sample)

    private func settings(key: NoteName = .c, octaves: [Int] = [3, 4, 5], scale: ScaleType = .major) -> PracticeSettingsSnapshot {
        PracticeSettingsSnapshot(key: Key(root: key), scaleType: scale, allowedOctaves: octaves, melodySourceType: .learning)
    }

    private func sequence(
        _ phraseId: String,
        _ range: Range<Int>,
        settings: PracticeSettingsSnapshot,
        library: LearningLibrary? = nil
    ) -> MelodySequence {
        let library = library ?? self.library
        let generator = SequenceGenerator(learningLibrary: { library })
        return generator.generate(settings: settings, seed: LearningSeed(phraseId: phraseId, range: range).seed)
    }

    private func pitches(_ sequence: MelodySequence) -> [UInt8] {
        sequence.notes.map(\.midiNoteNumber)
    }

    func testExcerptSitsOnTheTonicOfTheCurrentKey() {
        XCTAssertEqual(pitches(sequence("twinkle-01", 0..<5, settings: settings())), [60, 60, 67, 67, 69])
        XCTAssertEqual(pitches(sequence("twinkle-01", 0..<5, settings: settings(key: .g))), [55, 55, 62, 62, 64])
        XCTAssertEqual(pitches(sequence("twinkle-01", 0..<5, settings: settings(key: .a, octaves: [4]))), [57, 57, 64, 64, 66])
    }

    func testALaterExcerptKeepsItsPlaceInThePhraseAndTheSong() {
        XCTAssertEqual(pitches(sequence("twinkle-01", 10..<14, settings: settings())), [64, 62, 62, 60])
        XCTAssertEqual(pitches(sequence("twinkle-02", 0..<7, settings: settings())), [67, 67, 65, 65, 64, 64, 62])
        XCTAssertEqual(pitches(sequence("twinkle-02", 0..<7, settings: settings(octaves: [2, 3]))), [55, 55, 53, 53, 52, 52, 50])
    }

    func testRealRhythmIsKept() {
        let riff = sequence("sample-minor-riff-01", 0..<9, settings: settings())
        XCTAssertEqual(riff.notes.map(\.durationBeats), [0.5, 0.5, 1, 0.5, 0.5, 1, 1.5, 0.5, 2])
        XCTAssertEqual(riff.notes.map(\.startBeat), [0, 0.5, 1, 2, 2.5, 3, 4, 5.5, 6])

        let tail = sequence("twinkle-01", 5..<10, settings: settings())
        XCTAssertEqual(tail.notes.map(\.durationBeats), [1, 2, 1, 1, 1])
        XCTAssertEqual(tail.notes.map(\.startBeat), [0, 1, 3, 4, 5], "an excerpt starts on beat 0 wherever it sits in the phrase")
    }

    func testNotesOutsideTheScaleAndBelowTheTonicArePlayedAsWritten() {
        let riff = sequence("sample-minor-riff-01", 0..<9, settings: settings())
        XCTAssertEqual(pitches(riff), [60, 63, 67, 66, 67, 70, 72, 58, 60])
        XCTAssertEqual(riff.scaleType, .naturalMinor, "the song's mode names the scale its notes are scored against")
        XCTAssertNil(ScoringService().scaleDegree(for: 66, in: Scale(key: riff.key, type: riff.scaleType)))
    }

    func testASongWiderThanTheAllowedOctavesIsNotFolded() {
        let riff = sequence("sample-minor-riff-01", 0..<9, settings: settings(octaves: [4]))
        XCTAssertEqual(pitches(riff), [60, 63, 67, 66, 67, 70, 72, 58, 60])
    }

    func testTheSequenceNamesItsSongPhraseAndNotes() {
        let excerpt = sequence("twinkle-01", 5..<10, settings: settings())
        XCTAssertEqual(excerpt.sourceId, "learning:twinkle-01:5:5")
        XCTAssertEqual(excerpt.sourceName, "Twinkle Twinkle Little Star, phrase 1, notes 6-10 of 14")
        XCTAssertEqual(sequence("twinkle-03", 0..<7, settings: settings()).sourceName, "Twinkle Twinkle Little Star, phrase 3")
    }

    func testASeedMeansTheSameExcerptAfterTheDeckChanges() {
        let before = sequence("twinkle-02", 0..<4, settings: settings())
        let sample = LearningFixture.sample
        let grown = LearningDeck(version: 1, songs: [LearningFixture.song("new", noteCounts: [9, 9]), sample.songs[1], sample.songs[0]])

        let after = sequence("twinkle-02", 0..<4, settings: settings(), library: LearningLibrary(deck: grown))

        XCTAssertEqual(after.seed, before.seed)
        XCTAssertEqual(after.notes, before.notes)
    }

    func testASeedThatNamesNothingInTheDeckPlaysARandomMelody() {
        let stale = sequence("removed-phrase", 0..<4, settings: settings())
        XCTAssertNil(stale.sourceId)
        XCTAssertTrue(settings().melodyLengthRange.contains(stale.notes.count))

        let pastTheEnd = sequence("twinkle-02", 5..<9, settings: settings())
        XCTAssertNil(pastTheEnd.sourceId)
    }

    func testSeedRoundTripsItsPhraseAndRange() {
        let seed = LearningSeed(phraseId: "twinkle-01", range: 10..<14)
        let decoded = LearningSeed(seed: seed.seed)
        XCTAssertEqual(decoded, seed)
        XCTAssertEqual(decoded.range, 10..<14)
        XCTAssertNotEqual(LearningSeed.key(for: "twinkle-01"), LearningSeed.key(for: "twinkle-02"))
        XCTAssertEqual(LearningSeed(phraseId: "p", range: 0..<255).seed & 0xFFFF, 255)
    }
}
