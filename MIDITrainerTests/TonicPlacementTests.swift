import XCTest
@testable import MIDITrainer

/// The same allowed octaves cover about the same part of the keyboard in every key.
final class TonicPlacementTests: XCTestCase {
    private let middleC = 60

    private func billboard(_ root: NoteName, seed: UInt64) -> [Int] {
        let settings = PracticeSettingsSnapshot(key: Key(root: root), melodySourceType: .billboard)
        return SequenceGenerator().generate(settings: settings, seed: seed).notes.map { Int($0.midiNoteNumber) }
    }

    func testEveryKeysOctaveStartsWithinATritoneOfThatOctavesC() {
        for root in NoteName.allCases {
            let tonic = Key(root: root).tonic(octave: 4)
            XCTAssertEqual(tonic % 12, root.rawValue)
            XCTAssertLessThanOrEqual(abs(tonic - middleC), 6, "\(root)")
        }
    }

    func testKeysFromGUpCountFromTheTonicBelowC() {
        XCTAssertEqual(Key(root: .c).tonic(octave: 4), 60)
        XCTAssertEqual(Key(root: .fSharp).tonic(octave: 4), 66)
        XCTAssertEqual(Key(root: .g).tonic(octave: 4), 55)
        XCTAssertEqual(Key(root: .a).tonic(octave: 4), 57)
        XCTAssertEqual(Key(root: .b).tonic(octave: 4), 59)
    }

    func testOctavesThreeToFiveInAMajorRunFromA2ToA5() {
        let scale = Scale(key: Key(root: .a), type: .major)
        XCTAssertEqual(scale.midiNoteNumber(for: .i, octave: 3), 45)
        XCTAssertEqual(scale.midiNoteNumber(for: .vii, octave: 5), 80)
        XCTAssertEqual(scale.midiNoteNumber(for: .viii, octave: 5), 81)
    }

    func testATonicsOctaveIsTheOneItsNotesAreCountedFrom() {
        for root in NoteName.allCases {
            let key = Key(root: root)
            for octave in 0...8 {
                XCTAssertEqual(key.octave(ofTonic: key.tonic(octave: octave)), octave, "\(root)")
            }
        }
    }

    func testASeedIsTheSameMelodyInEveryKeyNeverMoreThanATritoneFromC() {
        for seed: UInt64 in 1...40 {
            let inC = billboard(.c, seed: seed)
            for root in NoteName.allCases {
                let shift = Key(root: root).tonic(octave: 4) - middleC
                XCTAssertEqual(billboard(root, seed: seed), inC.map { $0 + shift }, "\(root), seed \(seed)")
            }
        }
    }

    func testAnIntervalDrillMissedInAIsDrilledWhereItWasPlayed() {
        let scale = Scale(key: Key(root: .a), type: .major)
        let missed = FragmentExtractor().extract(notes: [57, 61], failedIndices: [1], scale: scale)[0]
        XCTAssertEqual(missed.fromOctave, 4)
        XCTAssertEqual(scale.midiNoteNumber(for: missed.fromDegree, octave: missed.fromOctave), 57)
        XCTAssertEqual(scale.midiNoteNumber(for: missed.toDegree, octave: missed.toOctave), 61)
    }
}
