# MIDI capture

The app records everything played on any connected MIDI keyboard, in every build, in the foreground and the background, and uploads each finished session to Memory Flash. There is no switch and nothing on screen (Sam's decision, 2026-11-29). The recordings are the raw material for a practice analyzer.

Code: `MIDITrainer/Services/Capture/`, started from `MIDITrainerApp.init`.

## What is recorded

Two taps, both upstream of everything else in the app, so capture and the features never affect each other:

- `CoreMIDITap`: a second CoreMIDI client connected to every source, whatever input is selected in the app. Each packet is logged untouched with its own CoreMIDI timestamp.
- `BluetoothMIDILink.packets`: each BLE-MIDI packet from the app's own Bluetooth link, untouched, so the keyboard's 13-bit millisecond timestamps are kept. Sam's Nord arrives this way (Yamaha MD-BT01).

A keyboard connected both ways at once would be logged twice, once per transport.

## Sessions

- The first MIDI event opens a session file in `Application Support/midi-capture/recording/`. Every record is written to the file as it arrives.
- Five minutes without MIDI ends the session, and so does a file reaching 4 MB (the next event continues in a new one). A finished file moves to `midi-capture/pending/`.
- A file still in `recording/` at launch belonged to a process that died; it is moved to `pending/` as it is, without a `sessionEnded` line.
- Lifecycle markers are written only into an open session.

## Log format, version 1

UTF-8 JSON Lines: one object per line, keys sorted. The file name is `<start in UTC>-<session id>.jsonl`. Every line has:

- `wall`: wall-clock time, ISO-8601 UTC with milliseconds. For a MIDI line, when the app received the packet.
- `host`: `mach_absolute_time` ticks. Ticks × `ticksNumer` ÷ `ticksDenom` (from the first line) is nanoseconds.

A MIDI line also has `source` (endpoint name), `transport` and `bytes` (lowercase hex):

- `"coremidi"`: one CoreMIDI packet of MIDI 1.0 bytes, possibly several messages. `host` is the packet's own timestamp, or the receive time when CoreMIDI gave none.
- `"ble"`: the BLE-MIDI characteristic value untouched (header byte with the high 6 timestamp bits, a timestamp byte with the low 7 bits before each message, running status allowed). `host` is when the packet was received.

A marker line has `marker` and sometimes `info` (an object of strings):

| Marker | `info` |
| --- | --- |
| `sessionStarted` (always first; its `wall` and `host` are the first event's) | `format` (`"1"`), `session` (UUID), `device`, `app`, `ticksNumer`, `ticksDenom`, `appState` (`foreground` or `background`), `link` (Bluetooth keyboard name, or empty) |
| `sessionEnded` (missing if the app was killed) | `reason`: `silence` or `full` |
| `enteredBackground`, `enteredForeground` | |
| `bluetoothLinkConnected`, `bluetoothLinkDisconnected` | `name` (on connect) |
| `audioInterruptionBegan`, `audioInterruptionEnded` | |
| `midiSetupChanged` | |
| `backgroundAudioStarted`, `backgroundAudioStopped` | |

```
{"host":4200,"info":{"app":"2.1 (10)","appState":"foreground","device":"Sam's iPad","format":"1","link":"MD-BT01","session":"5B0C1A2E-0000-4000-8000-000000000001","ticksDenom":"3","ticksNumer":"125"},"marker":"sessionStarted","wall":"2026-11-29T20:00:00.000Z"}
{"bytes":"8080903c64","host":4200,"source":"MD-BT01","transport":"ble","wall":"2026-11-29T20:00:00.000Z"}
{"host":9100,"marker":"enteredBackground","wall":"2026-11-29T20:00:40.000Z"}
```

Memory Flash's server and its converter read this format (`docs/midi-recordings.md` in that repo). A change that an old reader would get wrong needs a new `format` number.

## Upload

`CaptureUploader` sends each file in `pending/`, oldest first, to `POST midi-recordings` on Memory Flash through `CardsAPIClient` (the same login as the Cards tab and syncing): session id, device name, start, last note, MIDI line count, and the file as raw DEFLATE in base64. A file is deleted only when the server answers with that session's id; the server accepts a repeat of a session it already has, so a retry is always safe.

It tries at launch, when a session finishes, when the app comes to the foreground, and when the network comes back. Signed out or offline, files wait. Past 200 MB of waiting files the oldest are dropped, so a device that never signs in can't fill up.

## Staying awake in the background

`UIBackgroundModes` declares `audio` and `bluetooth-central`.

- **Audio.** While the keyboard is in use, the piano's audio engine keeps running in the background (`.playback`, mixing with other apps), which keeps iOS from suspending the app. Six minutes after the last note the engine stops and the app is allowed to sleep (`BackgroundAudioPolicy`).
- **Bluetooth.** While the app sleeps, iOS wakes it for each packet from the keyboard (about 10 seconds per wake); the first packet restarts the audio engine. The central manager has a restoration id, so after iOS closes the app to free memory it relaunches it in the background when the keyboard sends data or reconnects.
- A CoreMIDI (USB) keyboard has only the audio mechanism: once the app sleeps, its notes are missed until the app is opened or a Bluetooth packet wakes it.
- In the background the features must stay deaf: `CoreMIDIAdapter` holds note-ons back from `noteEvents` there, or Practice and Cards would grade what is played for another app. Play-through listens to `playedNotes`, which is never held back.

### Not proven on a device

The Simulator never suspends a backgrounded app (a build with no background modes kept running for minutes), has no Bluetooth, and cannot see the Mac's MIDI devices. So these are untested until run on the iPad:

- that the running engine keeps the app alive for a whole practice session with the iPad locked or forScore in front;
- that `bluetooth-central` wakes deliver every packet, and how late;
- that the audio session can be restarted from a background wake;
- that state restoration relaunches the app. iOS does not do this after the user swipes the app away.

A session log shows what happened: `enteredBackground`, `backgroundAudioStarted` and the gaps between events.

## Play-through

Settings → Keyboard → "Play keyboard through this device" (off by default) sounds the selected keyboard's notes with the app's piano, in the foreground and the background (`KeyboardPlayThrough`). A key sounds until it is lifted or the sustain pedal comes up. Notes outside the recorded samples (E2 to C6) play the nearest sample retuned. While it is on, Practice's own per-device "Play Piano Sounds" stays quiet so notes don't double.

## Checking it in the Simulator

Launch a Debug build with `MIDI_CAPTURE_DEMO=1` (`SIMCTL_CHILD_MIDI_CAPTURE_DEMO=1 xcrun simctl launch …`): a keyboard inside the app plays a scale twice, the second time under the pedal. The session appears in the app container's `Library/Application Support/midi-capture/recording/`, and `Documents/capture-demo.json` reports the loudest piano output while playing and after release. Relaunch to queue the session for upload. `-CardsAPIURL http://localhost:<port>` points a Debug build at a local Memory Flash.
