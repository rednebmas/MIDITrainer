import XCTest
@testable import MIDITrainer

final class FragmentExtractorTests: XCTestCase {
    private let extractor = FragmentExtractor()
    private let cMajor = Scale(key: Key(root: .c), type: .major)

    func testKeepsStartFixedAndMovesTargetUpAndDown() {
        // Missed C4->E4 (a major 3rd) drills C->E, then C->F (target up a step),
        // then C->D (target down a step). Start note C is fixed throughout.
        let fragments = extractor.extract(notes: [60, 64], failedIndices: [1], scale: cMajor)
        XCTAssertEqual(fragments, [
            ExtractedFragment(fromDegree: .i, fromOctave: 4, toDegree: .iii, toOctave: 4, intervalSemitones: 4),
            ExtractedFragment(fromDegree: .i, fromOctave: 4, toDegree: .iv, toOctave: 4, intervalSemitones: 5),
            ExtractedFragment(fromDegree: .i, fromOctave: 4, toDegree: .ii, toOctave: 4, intervalSemitones: 2),
        ])
    }

    func testTargetVariationCrossesOctaveBoundary() {
        // Missed G4->C5 (v->i): target up wraps to D5, target down to B4.
        let fragments = extractor.extract(notes: [67, 72], failedIndices: [1], scale: cMajor)
        XCTAssertEqual(fragments, [
            ExtractedFragment(fromDegree: .v, fromOctave: 4, toDegree: .i, toOctave: 5, intervalSemitones: 5),
            ExtractedFragment(fromDegree: .v, fromOctave: 4, toDegree: .ii, toOctave: 5, intervalSemitones: 7),
            ExtractedFragment(fromDegree: .v, fromOctave: 4, toDegree: .vii, toOctave: 4, intervalSemitones: 4),
        ])
    }

    func testVariationCollapsingOntoStartIsDropped() {
        // Missed C4->D4 (a 2nd): the down-variation would be C->C, so it is dropped.
        let fragments = extractor.extract(notes: [60, 62], failedIndices: [1], scale: cMajor)
        XCTAssertEqual(fragments, [
            ExtractedFragment(fromDegree: .i, fromOctave: 4, toDegree: .ii, toOctave: 4, intervalSemitones: 2),
            ExtractedFragment(fromDegree: .i, fromOctave: 4, toDegree: .iii, toOctave: 4, intervalSemitones: 4),
        ])
    }

    func testVariationsHaveDistinctIdentities() {
        let fragments = extractor.extract(notes: [60, 64], failedIndices: [1], scale: cMajor)
        let identities = Set(fragments.map { $0.identity(octaveMatters: false) })
        XCTAssertEqual(identities.count, fragments.count)
    }

    func testRepeatedNoteYieldsNothing() {
        // A unison transition (C4->C4) is not an interval; no drills at all.
        XCTAssertEqual(extractor.extract(notes: [60, 60], failedIndices: [1], scale: cMajor), [])
    }

    func testIndexZeroFailureYieldsNothing() {
        XCTAssertEqual(extractor.extract(notes: [60, 64], failedIndices: [0], scale: cMajor), [])
    }

    func testChromaticNoteYieldsNothing() {
        // F#4 (66) is not in C major
        XCTAssertEqual(extractor.extract(notes: [60, 66], failedIndices: [1], scale: cMajor), [])
    }

    func testVariationsStayInScaleForWrappingRoots() {
        // A major: A4 (69) up a major third to C#5 (73). Each variation must
        // re-render in key; the original pair must round-trip to 69->73.
        let aMajor = Scale(key: Key(root: .a), type: .major)
        let fragments = extractor.extract(notes: [69, 73], failedIndices: [1], scale: aMajor)
        XCTAssertEqual(fragments.count, 3)
        XCTAssertEqual(aMajor.midiNoteNumber(for: fragments[0].fromDegree, octave: fragments[0].fromOctave), 69)
        XCTAssertEqual(aMajor.midiNoteNumber(for: fragments[0].toDegree, octave: fragments[0].toOctave), 73)
        for f in fragments {
            XCTAssertNotNil(aMajor.midiNoteNumber(for: f.fromDegree, octave: f.fromOctave))
            XCTAssertNotNil(aMajor.midiNoteNumber(for: f.toDegree, octave: f.toOctave))
        }
    }
}

final class FragmentIdentityTests: XCTestCase {
    private let fragment = ExtractedFragment(
        fromDegree: .v, fromOctave: 4, toDegree: .i, toOctave: 5, intervalSemitones: 5
    )

    func testOctaveIgnoredWhenOctaveDoesNotMatter() {
        let other = ExtractedFragment(
            fromDegree: .v, fromOctave: 3, toDegree: .i, toOctave: 4, intervalSemitones: 5
        )
        XCTAssertEqual(fragment.identity(octaveMatters: false), other.identity(octaveMatters: false))
        XCTAssertNotEqual(fragment.identity(octaveMatters: true), other.identity(octaveMatters: true))
    }

    func testDirectionDistinguishesIdentities() {
        let descending = ExtractedFragment(
            fromDegree: .v, fromOctave: 4, toDegree: .i, toOctave: 4, intervalSemitones: -7
        )
        XCTAssertNotEqual(fragment.identity(octaveMatters: false), descending.identity(octaveMatters: false))
    }
}

final class ScaleDegreeShiftTests: XCTestCase {
    func testStepsWithinScaleKeepOctave() {
        XCTAssertEqual(ScaleDegree.iii.shifted(by: 1, octave: 4)?.degree, .iv)
        XCTAssertEqual(ScaleDegree.iii.shifted(by: 1, octave: 4)?.octave, 4)
        XCTAssertEqual(ScaleDegree.iii.shifted(by: -1, octave: 4)?.degree, .ii)
        XCTAssertEqual(ScaleDegree.iii.shifted(by: -1, octave: 4)?.octave, 4)
    }

    func testStepUpFromSeventhCarriesOctave() {
        let result = ScaleDegree.vii.shifted(by: 1, octave: 4)
        XCTAssertEqual(result?.degree, .i)
        XCTAssertEqual(result?.octave, 5)
    }

    func testStepDownFromFirstCarriesOctave() {
        let result = ScaleDegree.i.shifted(by: -1, octave: 4)
        XCTAssertEqual(result?.degree, .vii)
        XCTAssertEqual(result?.octave, 3)
    }

    func testZeroStepIsIdentity() {
        let result = ScaleDegree.iv.shifted(by: 0, octave: 2)
        XCTAssertEqual(result?.degree, .iv)
        XCTAssertEqual(result?.octave, 2)
    }

    func testOctaveDegreeHasNoPlaceInSevenToneCycle() {
        XCTAssertNil(ScaleDegree.viii.shifted(by: 1, octave: 4))
    }
}

final class IntervalNameTests: XCTestCase {
    func testLabels() {
        XCTAssertEqual(IntervalName.label(semitones: 0), "U")
        XCTAssertEqual(IntervalName.label(semitones: 5), "↑P4")
        XCTAssertEqual(IntervalName.label(semitones: -4), "↓M3")
        XCTAssertEqual(IntervalName.label(semitones: 12), "↑8ve")
        XCTAssertEqual(IntervalName.label(semitones: -14), "↓14st")
    }
}
