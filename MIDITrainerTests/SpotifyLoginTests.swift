import XCTest
@testable import MIDITrainer

@MainActor
final class SpotifyLoginTests: XCTestCase {
    private let login = SpotifyLogin(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk", state: "abc")

    func testTheChallengeIsTheHashOfTheVerifier() {
        XCTAssertEqual(login.challenge, "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM", "the example in RFC 7636, appendix B")
    }

    func testAFreshLoginHasAVerifierSpotifyAccepts() {
        let fresh = SpotifyLogin()
        XCTAssertTrue((43...128).contains(fresh.verifier.count))
        XCTAssertTrue(fresh.verifier.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "-._~".contains($0)) })
        XCTAssertNotEqual(fresh.verifier, SpotifyLogin().verifier)
        XCTAssertNotEqual(fresh.state, SpotifyLogin().state)
    }

    func testThePageHeSignsInOnAsksForACodeForThisApp() throws {
        let url = login.authorizeURL(clientID: "client")
        let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        let query = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value) })
        XCTAssertEqual(url.host, "accounts.spotify.com")
        XCTAssertEqual(url.path, "/authorize")
        XCTAssertEqual(query["client_id"], "client")
        XCTAssertEqual(query["response_type"], "code")
        XCTAssertEqual(query["redirect_uri"], "miditrainer://spotify-login")
        XCTAssertEqual(query["code_challenge_method"], "S256")
        XCTAssertEqual(query["code_challenge"], login.challenge)
        XCTAssertEqual(query["state"], "abc")
        XCTAssertEqual(query["scope"], "user-modify-playback-state user-read-playback-state")
    }

    func testTheCodeIsReadFromSpotifysAnswer() throws {
        let answer = try XCTUnwrap(URL(string: "miditrainer://spotify-login?code=xyz&state=abc"))
        XCTAssertEqual(try login.code(from: answer), "xyz")
    }

    func testAnAnswerToAnotherLoginIsRefused() throws {
        let answer = try XCTUnwrap(URL(string: "miditrainer://spotify-login?code=xyz&state=other"))
        XCTAssertThrowsError(try login.code(from: answer)) { XCTAssertEqual($0 as? SpotifyFailure, .refused("state")) }
    }

    func testSpotifySayingNoIsRefusedInItsOwnWords() throws {
        let answer = try XCTUnwrap(URL(string: "miditrainer://spotify-login?error=access_denied&state=abc"))
        XCTAssertThrowsError(try login.code(from: answer)) { XCTAssertEqual($0 as? SpotifyFailure, .refused("access_denied")) }
    }
}
