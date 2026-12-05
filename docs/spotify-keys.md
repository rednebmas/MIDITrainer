# Spotify keys

Two keys of the MIDI keyboard run the song playing on Sam's Spotify account, on whichever device is playing it: one sends it back to its start, one pauses and resumes it. The rules are in `AGENTS.md`, "Spotify keys rules".

## Setup

1. Sam's Spotify developer app is made at https://developer.spotify.com/dashboard, with the redirect URI `miditrainer://spotify-login` and the Web API ticked. A development-mode app needs its owner to have Spotify Premium.
2. Its client ID goes in `~/.config/miditrainer/Secrets.xcconfig`, for Debug builds only:

   ```
   SPOTIFY_CLIENT_ID[config=Debug] = <client id>
   ```

   `Info.plist` hands it to the app as `SpotifyClientID`. The client ID is not a secret (the sign-in uses PKCE and no client secret), but it is Sam's, so it stays out of this public repo.
3. On the device: Settings, Spotify, Connect Spotify. Then Set on each row and press the key.

A key from C7 up is left out of his playing by the piano coach's scripts (`~/code/brain/piano/scripts/metronome_runs.py`, `TOP_KEYS`), like the metronome and lesson keys. A lower key is counted as a note he played.

## How it works

- `SpotifyLogin` is one try at signing in: authorization code with PKCE, through the system's sign-in sheet (`webAuthenticationSession`), which hands back the `miditrainer://spotify-login` link itself, so `ContentView.onOpenURL` never sees it.
- `SpotifyAccount` keeps the tokens (`KeychainSpotifyTokens`), refreshes the hour-long access token when it has under a minute left or Spotify turned it down, and signs out when Spotify answers a refresh with `invalid_grant`.
- `SpotifyPlayer` sends the commands. Back to the start is `PUT /v1/me/player/seek?position_ms=0`. Play/pause reads `GET /v1/me/player` and sends `PUT …/pause` or `PUT …/play`; with nothing on Spotify the read answers 204 and the press says so.
- `SpotifyRemote` belongs to the app: it hears the command keys from `CoreMIDIAdapter.commandPresses`, in front and behind, and tells the keyboard which keys are Spotify's while Spotify is connected.

## What Spotify's documentation says (read 2026-12-05)

- Seek, pause, play and reading the playback state are all still open to development-mode apps after the February 2026 cuts: https://developer.spotify.com/documentation/web-api/references/changes/february-2026
- Seek, pause and play work only for Premium users, and act on the active device unless a `device_id` is given: https://developer.spotify.com/documentation/web-api/reference/seek-to-position-in-currently-playing-track
- A development-mode app needs a Premium owner and takes five users: https://developer.spotify.com/documentation/web-api/tutorials/february-2026-migration-guide
- A PKCE refresh is `grant_type=refresh_token` with the refresh token and the client ID, and may come back with no new refresh token: https://developer.spotify.com/documentation/web-api/tutorials/refreshing-tokens
- Redirect URIs must be HTTPS or a loopback address, and the page says nothing of custom schemes: https://developer.spotify.com/documentation/web-api/concepts/redirect_uri. Spotify's own iOS libraries still document a custom scheme (https://github.com/spotify/ios-auth). If the dashboard refuses `miditrainer://spotify-login`, the way round is an HTTPS page on Memory Flash that hands over to it, as the lesson link does.

## In the Simulator

Nobody can sign in to Spotify there and no keyboard can be played, so a Debug build has a demo (`SpotifyDemo`):

- `scripts/run-in-simulator.sh SPOTIFY_DEMO=21,23` connects the app to a Spotify inside the app that answers a fifth of a second late with a song that pauses and resumes, and a keyboard inside the app strikes A0 and B0 in turn, one every four seconds, from five seconds after launch. Give the rows those keys in Settings and "Last press" follows them.
- `SPOTIFY_DEMO_NOTHING=1` beside it makes that Spotify have nothing playing, for the look of a press that failed.
- `scripts/run-in-simulator.sh -SPOTIFY_CLIENT_ID=0123456789abcdef0123456789abcdef` shows the section signed out, and Connect Spotify opens Spotify's real sign-in page.

## Still unproven on a device (2026-12-05)

Checked so far: the unit tests, and by hand in the iPad Simulator the section signed out and connected, both keys learned and fired, a failed press, dark appearance, closing the sign-in sheet, and Spotify's sign-in page opening. Not yet seen on Sam's iPad with his account:

- A real sign-in, and whether Spotify's dashboard takes the custom-scheme redirect URI.
- How long a press takes from the key to the song starting again. It goes through Spotify's servers; "Last press" shows how long Spotify took to answer.
- A press with the iPad locked or another app in front.
- What Spotify answers when the song has been paused long enough for the iPhone to stop being the active device.
