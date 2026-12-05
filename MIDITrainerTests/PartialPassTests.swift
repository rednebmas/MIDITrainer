import XCTest
@testable import MIDITrainer

final class PartialPassTests: XCTestCase {
    /// How every build from before partial passes reads the body of a `pass` result: `LessonPass` as it was
    /// from the first Lessons build (c01ccf1) on, less its optional metronome. It stays as it is here, so the
    /// rule holds whatever becomes of `LessonPass`.
    private struct PassAsOlderBuildsReadIt: Decodable {
        let tempo: Int
        let clickOn: Bool
        let share: Double
        let clean: Bool
        let offMs: Double?
        let leadMs: Double?
        let missedBars: [Int]
        var covered: Int?
    }

    private let section = LessonFixtures.bundle("2026-11-29").section("score-4")!
    private let bars = BarSelection(sectionId: "score-4", from: 9, to: 16)

    private func pass(clean: Bool = true, playAlong: Bool? = nil) -> LessonPass {
        LessonPass(
            tempo: 70, clickOn: true, share: clean ? 1 : 0.41, clean: clean, offMs: 31, leadMs: -12, missedBars: [], metronome: nil,
            playAlong: playAlong
        )
    }

    private func result<Body: Encodable>(_ body: Body) -> LessonResult {
        LessonResult(
            id: "r1", kind: .pass, lessonId: "2026-11-29", targetId: section.id, at: Date(timeIntervalSince1970: 1_800_000_000),
            device: "iPad", body
        )
    }

    private func json(_ partial: PartialPass?) throws -> [String: Any] {
        let body = Data(result(try XCTUnwrap(partial)).body.utf8)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
    }

    private func finished(share: Double, missed: [Int], leftAtBar: Int?) -> SectionPlayer.Finished {
        let verdict = LessonVerdict(green: [], share: share, bars: section.bars.map { .init(number: $0.number, ok: !missed.contains($0.number)) })
        let judged = JudgedPass(take: LessonFixtures.take([], [], clickOn: false), verdict: verdict, leftAtBar: leftAtBar)
        return SectionPlayer.Finished(run: .init(section: section, tempo: 70, clickOn: false, selection: nil), pass: judged)
    }

    func testTheWholeSectionPlayedToItsEndIsAPassAndNotPartial() {
        XCTAssertNil(PartialPass(pass(), bars: nil, leftAtBar: nil))
    }

    func testBarsOnRepeatAreKeptWithTheirFirstAndLastBar() throws {
        let body = try json(PartialPass(pass(), bars: bars, leftAtBar: nil))
        XCTAssertEqual(Set(body.keys), ["pass", "bars"])
        XCTAssertEqual(body["bars"] as? [String: Int], ["from": 9, "to": 16])
        let kept = try XCTUnwrap(body["pass"] as? [String: Any])
        XCTAssertEqual(kept["tempo"] as? Int, 70)
        XCTAssertEqual(kept["clean"] as? Bool, true)
        XCTAssertEqual(kept["offMs"] as? Double, 31)
    }

    func testARunHeLeftSaysTheBarHeLeftItAtAndTheBarsOnRepeatIfItWasOnThem() throws {
        let whole = try json(PartialPass(pass(clean: false), bars: nil, leftAtBar: 5))
        XCTAssertEqual(Set(whole.keys), ["pass", "leftAtBar"])
        XCTAssertEqual(whole["leftAtBar"] as? Int, 5)
        let onBars = try json(PartialPass(pass(clean: false), bars: bars, leftAtBar: 12))
        XCTAssertEqual(Set(onBars.keys), ["pass", "bars", "leftAtBar"])
    }

    /// He did not play it by himself, so it counts for nothing on any build, whole section and clean as it is.
    func testAPassTheKeyboardPlayedAlongWithIsKeptAsPartialAndSaysSo() throws {
        let body = try json(PartialPass(pass(playAlong: true), bars: nil, leftAtBar: nil))
        XCTAssertEqual(Set(body.keys), ["pass"])
        let kept = try XCTUnwrap(body["pass"] as? [String: Any])
        XCTAssertEqual(kept["playAlong"] as? Bool, true)
        XCTAssertEqual(kept["clean"] as? Bool, true)
        XCTAssertNil(PartialPass(pass(playAlong: false), bars: nil, leftAtBar: nil))
    }

    func testABuildFromBeforePartialPassesFindsNoPassInOne() throws {
        let partials = [
            PartialPass(pass(), bars: bars, leftAtBar: nil), PartialPass(pass(clean: false), bars: bars, leftAtBar: 12),
            PartialPass(pass(clean: false), bars: nil, leftAtBar: 5), PartialPass(pass(playAlong: true), bars: nil, leftAtBar: nil)
        ]
        for partial in try partials.map({ try XCTUnwrap($0) }) {
            let stored = result(partial)
            XCTAssertEqual(stored.kind, .pass, "a kind every build and the server take")
            XCTAssertThrowsError(try JSONDecoder().decode(PassAsOlderBuildsReadIt.self, from: Data(stored.body.utf8)))
            XCTAssertNil(stored.pass)
            XCTAssertEqual(stored.partial, partial)
            XCTAssertEqual(try JSONDecoder().decode(LessonResult.self, from: JSONEncoder().encode(stored)), stored)
        }
    }

    func testAPassThroughTheSectionReadsAsItAlwaysHas() throws {
        let stored = result(pass())
        XCTAssertNoThrow(try JSONDecoder().decode(PassAsOlderBuildsReadIt.self, from: Data(stored.body.utf8)))
        XCTAssertEqual(stored.pass, pass())
        XCTAssertNil(stored.partial)
    }

    func testARunHeLeftIsNeverCleanAndHasMissedOnlyTheBarsTheMusicHadPassed() {
        let left = finished(share: 0.95, missed: [3, 7, 8, 9, 10], leftAtBar: 9).kept(click: nil)
        XCTAssertFalse(left.clean, "however much of it counted")
        XCTAssertEqual(left.missedBars, [3, 7, 8])
        XCTAssertEqual(left.share, 0.95)
        let ended = finished(share: 0.95, missed: [3, 24], leftAtBar: nil).kept(click: nil)
        XCTAssertTrue(ended.clean)
        XCTAssertEqual(ended.missedBars, [3, 24])
    }
}
