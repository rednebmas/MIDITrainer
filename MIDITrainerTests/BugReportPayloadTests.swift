import XCTest
@testable import MIDITrainer

final class BugReportPayloadTests: XCTestCase {
    func testTrimsTextAndAppendsAppInfo() throws {
        let payload = try XCTUnwrap(BugReportPayload(text: "  Keys overlap\n", screenshot: nil, appInfo: "MIDITrainer 2.0"))
        XCTAssertEqual(payload.text, "Keys overlap\n\nMIDITrainer 2.0")
        XCTAssertTrue(payload.images.isEmpty)
    }

    func testBlankTextMakesNoPayload() {
        XCTAssertNil(BugReportPayload(text: " \n ", screenshot: Data([1]), appInfo: "info"))
    }

    func testEncodesTheScreenshotAsABase64Image() throws {
        let payload = try XCTUnwrap(BugReportPayload(text: "x", screenshot: Data("jpeg".utf8), appInfo: "info"))
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(payload)) as? [String: Any]
        let image = try XCTUnwrap((json?["images"] as? [[String: String]])?.first)
        XCTAssertEqual(image, ["name": "screenshot.jpg", "data": Data("jpeg".utf8).base64EncodedString()])
    }
}
