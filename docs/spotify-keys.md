# Spotify keys

Two keys of the MIDI keyboard run the song playing on Sam's Spotify account, on whichever device is playing it: one sends it back to its start, one pauses and resumes it. While his playing is recorded, the song that is on and how far into it he is are written into the recording for his piano coach. The rules are in `AGENTS.md`, "Spotify keys rules".

## Setup

1. Sam's Spotify developer app is made at https://developer.spotify.com/dashboard, with the redirect URI `miditrainer://spotify-login` and the Web API ticked. A development-mode app needs its owner to have Spotify Premium.
2. Its client ID goes in `~/.config/miditrainer/Secrets.xcconfig`, for Debug builds only:

   ```
   SPOTIFY_CLIENT_ID[config=Debug] = <client id>
   ```

   `Info.plist` hands it to the app as `SpotifyClientID`. The client ID is not a secret (the sign-in uses PKCE and no client secret), but it is Sam's, so it stays out of this public repo.
3. On the device: Settings, Spotify, Connect Spotify. Then Set on each row and press the key.

The piano coach's scripts read each press from its `spotifyKey` marker and take the strike out of his playing (`~/code/brain/piano/scripts/spotify_keys.py`), whatever the key. A strike with no marker, such as the press that sets a key, is still a key he played, and from C7 up the scripts take it for a metronome tap. Sam set F♯7 for back to the start and G7 for play/pause on 2026-12-05.

## How it works

- `SpotifyLogin` is one try at signing in: authorization code with PKCE, through the system's sign-in sheet (`webAuthenticationSession`), which hands back the `miditrainer://spotify-login` link itself, so `ContentView.onOpenURL` never sees it.
- `SpotifyAccount` keeps the tokens (`KeychainSpotifyTokens`), refreshes the hour-long access token when it has under a minute left or Spotify turned it down, and signs out when Spotify answers a refresh with `invalid_grant`.
- `SpotifyPlayer` sends the commands. Back to the start is `PUT /v1/me/player/seek?position_ms=0`. Play/pause reads `GET /v1/me/player` and sends `PUT …/pause` or `PUT …/play`; with nothing on Spotify the read answers 204 and the press says so.
- `SpotifySongWatch` asks `SpotifyPlayer.playback()` (the same `GET /v1/me/player`, under the `user-read-playback-state` permission the sign-in already asks for) what is on, and `MIDICapture.mark(songsOf:)` writes each answer into the recording as a `spotifySong` marker (`docs/midi-capture.md`). Only a key that is being recorded asks: when the last asking is 15 seconds old, and at once after a Spotify key that worked. The answer carries the position in the song, so a reading that comes 15 seconds after the song changed still says when it began.
- `SpotifyRemote` belongs to the app: it hears the command keys from `CoreMIDIAdapter.commandPresses`, in front and behind, and tells the keyboard which keys are Spotify's while Spotify is connected.

## What Spotify's documentation says (read 2026-12-05)

- Seek, pause, play and reading the playback state are all still open to development-mode apps after the February 2026 cuts: https://developer.spotify.com/documentation/web-api/references/changes/february-2026
- Seek, pause and play work only for Premium users, and act on the active device unless a `device_id` is given: https://developer.spotify.com/documentation/web-api/reference/seek-to-position-in-currently-playing-track
- A development-mode app needs a Premium owner and takes five users: https://developer.spotify.com/documentation/web-api/tutorials/february-2026-migration-guide
- There is no webhook, push or subscription for what is playing: every Player endpoint is a plain request (https://developer.spotify.com/documentation/web-api/reference/get-the-users-currently-playing-track). The Web Playback SDK's `player_state_changed` covers only a player the SDK itself makes in a browser, and Spotify Soloist's websocket only a headless client that is itself the playback device, on Linux, Mac or Windows (https://developer.spotify.com/documentation/soloist).
- Rate limits are counted over a rolling 30 seconds, with no number given, and are lower for a development-mode app; a limited request answers 429 with `Retry-After` (https://developer.spotify.com/documentation/web-api/concepts/rate-limits). One asking every 15 seconds is four a minute.
- Audio features (a track's tempo and key) is marked deprecated (https://developer.spotify.com/documentation/web-api/reference/get-audio-features), so the marker has neither.
- The developer policy, III.14: "Do not use the Spotify Platform or any Spotify Content to train a machine learning or AI model or otherwise ingest Spotify Content into a machine learning or AI model", and the terms count metadata as Spotify Content (https://developer.spotify.com/policy, https://developer.spotify.com/terms). Sam chose to have the song written for his coach all the same.
- A PKCE refresh is `grant_type=refresh_token` with the refresh token and the client ID, and may come back with no new refresh token: https://developer.spotify.com/documentation/web-api/tutorials/refreshing-tokens
- Redirect URIs must be HTTPS or a loopback address, and the page says nothing of custom schemes: https://developer.spotify.com/documentation/web-api/concepts/redirect_uri. Spotify's own iOS libraries still document a custom scheme (https://github.com/spotify/ios-auth), and Spotify took `miditrainer://spotify-login` when Sam signed in on 2026-12-05. The authorize page checks the client ID and the redirect URI only after the login, so an unauthenticated request proves nothing about either; the token endpoint answers `invalid_client` for an unknown client ID.

## In the Simulator

Nobody can sign in to Spotify there and no keyboard can be played, so a Debug build has a demo (`SpotifyDemo`):

- `scripts/run-in-simulator.sh SPOTIFY_DEMO=21,23` connects the app to a Spotify inside the app that answers a fifth of a second late with a song that pauses, resumes and goes back to its start, and a keyboard inside the app strikes A0 and B0 in turn, one every four seconds, from five seconds after launch. Give the rows those keys in Settings and "Last press" follows them. Nothing is recorded in the Simulator, so each strike stands in for a recorded key, and "Noted with your playing" shows what the recording would be told.
- `SPOTIFY_DEMO_NOTHING=1` beside it makes that Spotify have nothing playing, for the look of a press that failed.
- `scripts/run-in-simulator.sh -SPOTIFY_CLIENT_ID=0123456789abcdef0123456789abcdef` shows the section signed out, and Connect Spotify opens Spotify's real sign-in page.

## On Sam's iPad (2026-12-05)

Checked before it reached the iPad: the unit tests, and by hand in the iPad Simulator the section signed out and connected, both keys learned and fired, a failed press, dark appearance, closing the sign-in sheet, and Spotify's sign-in page opening.

Sam signed in and set both keys on the iPad at 10:36 AM: "This works better than I expect, honestly." The recording of that minute holds 7 presses with the app in front, none failed. Spotify answered back to the start in 0.18 and 0.25 s, and play/pause, which reads the state before it sends, in 0.31 to 0.47 s. That is the time to Spotify's answer; when the iPhone's sound follows it was not measured.

The song marker, the same morning: with nothing on Spotify, nine askings over two minutes of his playing, 15 to 16 seconds apart, each answered in 0.07 to 0.29 s and written as `playing` false. With a song on his iPhone and no key played, nothing was asked. His first key over the song wrote a reading with its title, artist, ID, length and position, and three more followed 15 seconds apart, answered in 0.15 to 0.34 s. Timed at the middle of each answer, the four put the song's 0:00 within 0.10 s of one another. That is how steady Spotify's position is against the iPad's clock; how far the sound from the iPhone is from it was not measured.

Not yet seen:

- A press with the iPad locked or another app in front, and a song reading there.
- What Spotify answers when the song has been paused long enough for the iPhone to stop being the active device.
