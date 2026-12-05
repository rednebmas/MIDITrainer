import AuthenticationServices
import SwiftUI

struct SpotifySettingsSection: View {
    @Environment(\.spotify) private var spotify

    var body: some View {
        if let spotify { SpotifyKeysSection(spotify: spotify) }
    }
}

private struct SpotifyKeysSection: View {
    @ObservedObject var spotify: SpotifyRemote
    @EnvironmentObject private var settingsStore: SettingsStore
    @Environment(\.webAuthenticationSession) private var browser

    var body: some View {
        Section {
            if spotify.account.isConnected {
                KeyboardKeyRow(title: SpotifyKey.restart.title, key: $settingsStore.spotify.restartKey)
                KeyboardKeyRow(title: SpotifyKey.playPause.title, key: $settingsStore.spotify.playPauseKey)
                if let last = spotify.last { note(last.summary, isProblem: last.problem != nil) }
                Button("Disconnect Spotify", role: .destructive, action: spotify.account.disconnect)
            } else {
                Button("Connect Spotify") { Task { await spotify.connect(through: signInPage) } }
                if let problem = spotify.signInProblem { note(problem, isProblem: true) }
            }
        } header: {
            Text("Spotify")
        } footer: {
            Text(spotify.account.isConnected ? Self.connectedFooter : Self.signedOutFooter)
        }
    }

    private static let connectedFooter = "With a song playing on Spotify on any of your devices, these keys of your MIDI keyboard send it back to its start, and pause or resume it. They work in every part of the app and are never counted as notes."
    private static let signedOutFooter = "Lets keys of your MIDI keyboard send the song playing on Spotify back to its start and pause it, on whichever of your devices is playing. Needs Spotify Premium."

    private func note(_ text: String, isProblem: Bool) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(isProblem ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
    }

    private func signInPage(_ page: URL) async throws -> URL {
        do {
            return try await browser.authenticate(using: page, callback: .customScheme(SpotifyLogin.callbackScheme), additionalHeaderFields: [:])
        } catch ASWebAuthenticationSessionError.canceledLogin {
            throw CancellationError()
        }
    }
}

private extension SpotifyKey {
    var title: String {
        switch self {
        case .restart: "Back to the start"
        case .playPause: "Play / Pause"
        }
    }
}

private extension SpotifyRemote.Outcome {
    var summary: String {
        if let problem { return "Last press: \(key.title). \(problem)" }
        return "Last press: \(key.title), \(seconds.formatted(.number.precision(.fractionLength(2)))) s"
    }
}
