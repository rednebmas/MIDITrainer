import XCTest
@testable import MIDITrainer

@MainActor
final class SpotifyAccountTests: XCTestCase {
    private let wire = SpotifyWire()
    private let login = SpotifyLogin(verifier: "verifier", state: "abc")

    func testSigningInTradesTheCodeForTokensAndKeepsThem() async throws {
        let pocket = SpotifyPocket()
        let account = SpotifyFixtures.account(pocket, wire)
        XCTAssertFalse(account.isConnected)
        wire.answers = [SpotifyFixtures.grant(access: "A1", refresh: "R1")]
        var asked: URL?

        try await account.signIn(login) { page in
            asked = page
            return URL(string: "miditrainer://spotify-login?code=xyz&state=abc")!
        }

        XCTAssertEqual(asked, login.authorizeURL(clientID: "client"))
        XCTAssertEqual(wire.lines, ["POST /api/token"])
        XCTAssertEqual(wire.requests[0].url?.host, "accounts.spotify.com")
        XCTAssertEqual(wire.requests[0].value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded")
        XCTAssertEqual(wire.form(0), [
            "grant_type": "authorization_code", "code": "xyz", "redirect_uri": "miditrainer://spotify-login",
            "client_id": "client", "code_verifier": "verifier",
        ])
        XCTAssertTrue(account.isConnected)
        XCTAssertEqual(pocket.tokens, SpotifyFixtures.tokens())
    }

    func testASignInSpotifyRefusedLeavesHimSignedOut() async {
        let account = SpotifyFixtures.account(SpotifyPocket(), wire)
        do {
            try await account.signIn(login) { _ in URL(string: "miditrainer://spotify-login?error=access_denied&state=abc")! }
            XCTFail("a refused sign-in must throw")
        } catch {
            XCTAssertEqual(error as? SpotifyFailure, .refused("access_denied"))
        }
        XCTAssertFalse(account.isConnected)
        XCTAssertTrue(wire.requests.isEmpty)
    }

    func testATokenStillGoodIsUsedAsItIs() async throws {
        let account = SpotifyFixtures.account(SpotifyPocket(SpotifyFixtures.tokens()), wire)
        XCTAssertTrue(account.isConnected, "a login kept from an earlier launch")
        let token = try await account.accessToken()
        XCTAssertEqual(token, "A1")
        XCTAssertTrue(wire.requests.isEmpty)
    }

    func testATokenAboutToRunOutIsRefreshedAndTheRefreshTokenKeptWhenNoNewOneComes() async throws {
        let pocket = SpotifyPocket(SpotifyFixtures.tokens(expiresIn: 30))
        let account = SpotifyFixtures.account(pocket, wire)
        wire.answers = [SpotifyFixtures.grant(access: "A2")]

        let token = try await account.accessToken()

        XCTAssertEqual(token, "A2")
        XCTAssertEqual(wire.form(0), ["grant_type": "refresh_token", "refresh_token": "R1", "client_id": "client"])
        XCTAssertEqual(pocket.tokens, SpotifyFixtures.tokens(access: "A2", refresh: "R1"))
    }

    func testANewRefreshTokenReplacesTheOldOne() async throws {
        let pocket = SpotifyPocket(SpotifyFixtures.tokens())
        let account = SpotifyFixtures.account(pocket, wire)
        wire.answers = [SpotifyFixtures.grant(access: "A2", refresh: "R2")]

        let token = try await account.accessToken(refreshing: true)

        XCTAssertEqual(token, "A2")
        XCTAssertEqual(pocket.tokens, SpotifyFixtures.tokens(access: "A2", refresh: "R2"))
    }

    func testALoginSpotifyNoLongerAcceptsSignsHimOut() async {
        let pocket = SpotifyPocket(SpotifyFixtures.tokens(expiresIn: -10))
        let account = SpotifyFixtures.account(pocket, wire)
        wire.answers = [.init(status: 400, json: #"{"error":"invalid_grant","error_description":"Refresh token revoked"}"#)]
        do {
            _ = try await account.accessToken()
            XCTFail("a revoked login must throw")
        } catch {
            XCTAssertEqual(error as? SpotifyFailure, .signedOut)
        }
        XCTAssertFalse(account.isConnected)
        XCTAssertNil(pocket.tokens)
    }

    func testARefreshThatFailsForAnotherReasonKeepsTheLogin() async {
        let pocket = SpotifyPocket(SpotifyFixtures.tokens(expiresIn: -10))
        let account = SpotifyFixtures.account(pocket, wire)
        wire.answers = [.init(status: 503)]
        do {
            _ = try await account.accessToken()
            XCTFail("a refresh Spotify could not serve must throw")
        } catch {
            XCTAssertEqual(error as? SpotifyFailure, .rejected(status: 503, message: nil))
        }
        XCTAssertTrue(account.isConnected, "Spotify being down is no reason to make him sign in again")
        XCTAssertNotNil(pocket.tokens)
    }

    func testDisconnectingForgetsTheLogin() async {
        let pocket = SpotifyPocket(SpotifyFixtures.tokens())
        let account = SpotifyFixtures.account(pocket, wire)
        account.disconnect()
        XCTAssertFalse(account.isConnected)
        XCTAssertNil(pocket.tokens)
        do {
            _ = try await account.accessToken()
            XCTFail("with no login there is no token")
        } catch {
            XCTAssertEqual(error as? SpotifyFailure, .signedOut)
        }
    }
}
