import XCTest
import simd
@testable import MIDITrainer

final class GazeTests: XCTestCase {
    private let screen = CGSize(width: 1366, height: 1024)

    func testTheFilterHoldsStillOnAPointHeKeepsLookingAt() {
        var filter = GazeFilter()
        var last = CGPoint.zero
        for frame in 0..<60 { last = filter.filter(CGPoint(x: 400, y: 300), at: Double(frame) / 60) }
        XCTAssertEqual(last.x, 400, accuracy: 0.001)
        XCTAssertEqual(last.y, 300, accuracy: 0.001)
    }

    func testTheFilterCalmsJitterAsBigAsTheCamerasOnSamsIPad() {
        var filter = GazeFilter()
        var generator = SeededGenerator(seed: 7)
        var spread = 0.0
        for frame in 0..<600 {
            let wobble = Double.random(in: -300...300, using: &generator)
            let spike = frame % 23 == 0 ? 3000.0 : 0
            let smoothed = filter.filter(CGPoint(x: 500 + wobble + spike, y: 300), at: Double(frame) / 60)
            if frame > 180 { spread = max(spread, abs(smoothed.x - 500)) }
        }
        XCTAssertLessThan(spread, 80, "on Sam's iPad the camera's guesses moved 200 points a tenth of a second while he looked at one place")
    }

    func testOneWildFrameBarelyMovesTheLight() {
        var filter = GazeFilter()
        for frame in 0..<60 { _ = filter.filter(CGPoint(x: 400, y: 300), at: Double(frame) / 60) }
        let after = filter.filter(CGPoint(x: 3400, y: -2000), at: 1)
        XCTAssertEqual(after.x, 400, accuracy: 1)
        XCTAssertEqual(after.y, 300, accuracy: 1)
    }

    func testTheFilterFollowsAJumpAcrossThePageWithinHalfASecond() {
        var filter = GazeFilter()
        for frame in 0..<60 { _ = filter.filter(CGPoint(x: 100, y: 100), at: Double(frame) / 60) }
        var last = CGPoint.zero
        for frame in 60..<90 { last = filter.filter(CGPoint(x: 1100, y: 800), at: Double(frame) / 60) }
        XCTAssertGreaterThan(last.x, 900)
        XCTAssertGreaterThan(last.y, 660)
    }

    func testCalibrationUndoesAGuessThatIsShiftedStretchedAndMirrored() {
        let truth = GazeCalibration(xx: 0, xy: -1.4, x0: 1200, yx: 0.8, yy: 0, y0: -50)
        let targets = [CGPoint(x: 683, y: 512), CGPoint(x: 160, y: 120), CGPoint(x: 1200, y: 120), CGPoint(x: 1200, y: 900), CGPoint(x: 160, y: 900)]
        let pairs = targets.map { target in
            GazeCalibration.Pair(seen: CGPoint(x: (target.y + 50) / 0.8, y: (1200 - target.x) / 1.4), target: target)
        }
        let fitted = try! XCTUnwrap(GazeCalibration.fit(pairs))
        for pair in pairs {
            XCTAssertEqual(fitted.apply(pair.seen).x, truth.apply(pair.seen).x, accuracy: 0.01)
            XCTAssertEqual(fitted.apply(pair.seen).y, pair.target.y, accuracy: 0.01)
        }
        XCTAssertEqual(fitted.error(over: pairs), 0, accuracy: 0.01)
    }

    func testCalibrationNeedsThreeDotsNotInALine() {
        let line = (0..<5).map { GazeCalibration.Pair(seen: CGPoint(x: $0 * 10, y: $0 * 10), target: CGPoint(x: $0, y: 2 * $0)) }
        XCTAssertNil(GazeCalibration.fit(line))
        XCTAssertNil(GazeCalibration.fit(Array(line.prefix(2))))
    }

    func testAGazeRayMeetsTheScreenWhereItCrossesTheCamerasPlane() {
        let point = GazeScreen.crossing(from: SIMD3(0, 0, 0.5), toward: SIMD3(0.05, -0.02, 0.25))
        XCTAssertEqual(point!.x, 0.1, accuracy: 1e-9)
        XCTAssertEqual(point!.y, -0.04, accuracy: 1e-9)
        let mirrored = GazeScreen.crossing(from: SIMD3(0, 0, -0.5), toward: SIMD3(0.05, -0.02, -0.25))
        XCTAssertEqual(mirrored!.x, 0.1, accuracy: 1e-9, "a camera space with z the other way meets the screen at the same place")
        XCTAssertEqual(mirrored!.y, -0.04, accuracy: 1e-9)
        let backwards = GazeScreen.crossing(from: SIMD3(0, 0, 0.5), toward: SIMD3(-0.05, 0.02, 0.75))
        XCTAssertEqual(backwards!.x, 0.1, accuracy: 1e-9, "and so does a gaze given pointing the other way along the same line")
        XCTAssertNil(GazeScreen.crossing(from: SIMD3(0, 0, 0.5), toward: SIMD3(0.1, 0, 0.5)), "a line along the screen never meets it")
    }

    func testAPointBelowTheCameraIsDownTheScreenInPortraitAndAcrossItInLandscape() {
        let below = CGPoint(x: 0.1, y: 0)
        let portrait = GazeScreen(size: CGSize(width: 1024, height: 1366), orientation: .portrait).point(atCamera: below)
        XCTAssertEqual(portrait.x, 512)
        XCTAssertEqual(portrait.y, 490)

        let cameraOnTheLeft = GazeScreen(size: screen, orientation: .landscapeRight).point(atCamera: below)
        XCTAssertEqual(cameraOnTheLeft.x, 490)
        XCTAssertEqual(cameraOnTheLeft.y, 512)

        let cameraOnTheRight = GazeScreen(size: screen, orientation: .landscapeLeft).point(atCamera: below)
        XCTAssertEqual(cameraOnTheRight.x, 1366 - 490)
        XCTAssertEqual(cameraOnTheRight.y, 512)
    }

    func testCalibrationShowsEachDotAndGathersOnlyOnceHisEyesHaveGotThere() {
        var run = GazeCalibrationRun(screen: screen)
        XCTAssertEqual(run.step(at: 0)?.target, CGPoint(x: 683, y: 512))
        XCTAssertEqual(run.step(at: 0.2)?.isGathering, false)
        XCTAssertEqual(run.step(at: 2.0)?.index, 1)
        XCTAssertNil(run.step(at: 5 * GazeCalibrationRun.dotSeconds + 0.01))

        run.gather(CGPoint(x: 9999, y: 9999), at: 0.1)
        for (i, x) in [600.0, 610, 5000, 620, 615].enumerated() { run.gather(CGPoint(x: x, y: 500), at: 0.8 + Double(i) * 0.1) }
        XCTAssertEqual(run.pairs.count, 1, "only the dots he was shown")
        XCTAssertEqual(run.pairs[0].seen, CGPoint(x: 615, y: 500), "the middle of what was seen, a stray guess aside")
    }
}
