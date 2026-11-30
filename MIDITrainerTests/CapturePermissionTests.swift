import Combine
import CoreMIDI
import XCTest
@testable import MIDITrainer

final class FakePermissionServer: CapturePermissionRemote, @unchecked Sendable {
    enum Reply {
        case mayRecord(Bool)
        case fails(Error)
    }

    var reply: Reply

    init(_ reply: Reply) {
        self.reply = reply
    }

    func mayRecord() async throws -> Bool {
        switch reply {
        case .mayRecord(let answer): return answer
        case .fails(let error): throw error
        }
    }
}

@MainActor
final class CapturePermissionTests: XCTestCase {
    private var defaults: UserDefaults!
    private var server: FakePermissionServer!
    private var verdicts: [CapturePermission.Verdict] = []

    override func setUp() async throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: "capture-permission-\(UUID().uuidString)"))
        server = FakePermissionServer(.mayRecord(true))
    }

    private func permission() -> CapturePermission {
        let permission = CapturePermission(remote: server, defaults: defaults)
        permission.onVerdict = { [unowned self] in verdicts.append($0) }
        return permission
    }

    func testNothingIsAllowedUntilTheServerSaysSo() async {
        let permission = permission()
        XCTAssertFalse(permission.isAllowed)

        await permission.refresh()
        XCTAssertTrue(permission.isAllowed)
        XCTAssertEqual(verdicts, [.allowed])
    }

    func testAnAllowedAnswerIsRememberedForTheNextLaunch() async {
        await permission().refresh()
        XCTAssertTrue(permission().isAllowed, "a new launch starts allowed, before any answer")
    }

    func testAnAccountThatMayNotRecordIsRefused() async {
        await permission().refresh()
        server.reply = .mayRecord(false)

        let permission = permission()
        await permission.refresh()
        XCTAssertFalse(permission.isAllowed)
        XCTAssertEqual(verdicts.last, .refused)
        XCTAssertFalse(self.permission().isAllowed, "and the refusal is remembered too")
    }

    func testSigningOutStopsItWithoutBeingARefusal() async {
        let permission = permission()
        await permission.refresh()
        server.reply = .fails(CardsAPIClient.Failure.unauthorized)

        await permission.refresh()
        XCTAssertFalse(permission.isAllowed)
        XCTAssertEqual(verdicts, [.allowed, .signedOut])
    }

    func testNoAnswerLeavesTheLastOneStanding() async {
        let permission = permission()
        await permission.refresh()
        for failure in [URLError(.notConnectedToInternet) as Error, CardsAPIClient.Failure.rejected(status: 404, message: nil)] {
            server.reply = .fails(failure)
            await permission.refresh()
        }

        XCTAssertTrue(permission.isAllowed, "offline, or a server that doesn't know the question yet")
        XCTAssertEqual(verdicts, [.allowed])
    }
}
