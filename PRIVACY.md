# Privacy Policy for MIDITrainer

**Last updated: November 29, 2026**

## Overview

MIDITrainer is an ear training app that helps musicians improve their ability to recognize and play back melodies. This privacy policy explains how we handle your data.

## Data Collection

**We do not collect any personal data.**

MIDITrainer:
- Does not require an account. Logging in is needed only for the optional Cards tab and for optional syncing (see below)
- Does not collect analytics or usage data
- Does not use any third-party tracking services
- Does not transmit any data over the internet, unless you send a bug report, use the Cards tab, or turn on syncing (see below)
- Does not access your contacts, photos, or other personal information, except a photo you pick yourself for a bug report or for making cards

## Data Storage

Unless you turn on syncing (see below), all app data is stored locally on your device only. This includes:
- Your practice settings (key, scale, tempo preferences)
- Your practice history and statistics
- MIDI device preferences
- Your singing results (pitch accuracy numbers only, never audio)

With syncing off, this data never leaves your device and is not accessible to us or any third party.

## Syncing Between Devices

Syncing is off unless you turn it on in Settings. It keeps your practice history the same on each of your devices, through your Memory Flash account. If you turn it on:
- Your practice history is uploaded to Memory Flash and stored under your account: the melodies you were asked, each note you played and whether it was right, your queue of melodies to repeat, the deck of song phrases you are learning and how far you have got with each, your singing results (pitch accuracy numbers only, never audio), and your Tunerval answers.
- Your melody settings are uploaded too (key, scale, melody source, length, tempo, octaves and excluded degrees), so each device asks the same questions. Your other settings and MIDI device preferences are not uploaded.
- The device's name (such as "iPad") is stored so the app can tell you which device the history came from.
- If you choose to replace a device's history with the account's, the app first keeps a copy of the replaced history on that device.

Turning syncing off stops uploads from that device. The history already uploaded stays in your Memory Flash account until it is replaced or the account is deleted.

## Keyboard Recordings (Developer's Account Only)

The app is able to record what is played on a MIDI keyboard (MIDI data only, never audio) and upload it to Memory Flash. It does this for one account only: the developer's own Memory Flash account, which Memory Flash's server names. For every other account, and whenever you are not logged in, nothing you play is recorded, stored on the device or uploaded.

If you are logged in to Memory Flash, the app asks Memory Flash whether your account is that one when it starts and when you return to it. The answer is no for every account but the developer's, and the question carries nothing but your existing login.

## Bug Reports

Shaking the device, or tapping Report a Bug in Settings, opens a bug report form. Nothing is sent unless you tap Send. A report you send contains:
- The text you typed
- A screenshot of the app as it looked when the form opened, or a photo you chose in its place (you can also remove it)
- The app version, system version, and device model

Reports go to the developer's server (hosted on Google Cloud) and are used only to fix the app. They carry no name, account, or device identifier.

## Cards Tab (Memory Flash)

The Cards tab is optional. It lets you study flashcards from Memory Flash, the developer's flashcard service at mflash.riker.tech, using your Memory Flash account. If you log in:
- Your email and password are sent to Memory Flash to log in. The app keeps Memory Flash's login session on your device, not your password.
- The app loads your Memory Flash courses, decks, cards and deck statistics from Memory Flash to show them.
- Each card you answer, and how long it took, is saved to your Memory Flash account, the same as on the Memory Flash website.
- When you add cards, the text you type and any photo you attach are sent to Memory Flash, which passes them to its AI provider (OpenAI) to work out the cards. Memory Flash does not keep the text or photo, only the cards you choose to add. New decks and courses you create are saved to your Memory Flash account.
- While a deck is open, notes from your MIDI keyboard are passed to the Memory Flash card on screen so it can check your answer. MIDITrainer does not record them.

Signing out removes the Memory Flash session from your device. If you never open the Cards tab, nothing is sent to Memory Flash.

## MIDI Device Access

The app requires access to MIDI devices (via USB or Bluetooth) solely for the purpose of:
- Receiving your keyboard input during practice
- Sending MIDI output for melody playback
- Sounding your keyboard through the device, if you turn on "Play keyboard through this device" in Settings. While that is on, the app stays active in the background as long as you are playing, so the keyboard keeps sounding with another app open or the screen locked.

No data from your MIDI devices is stored or transmitted (the developer's own account is the one exception, described under Keyboard Recordings above).

## Bluetooth

If you use a Bluetooth MIDI device, the app will request Bluetooth permission. This is used exclusively for connecting to your MIDI keyboard, including while the app is in the background, and is not used for any tracking or data collection purposes.

## Microphone

The Sing tab requests microphone access to show your pitch as you sing. Microphone audio is analyzed live on your device and is neither recorded nor transmitted. Only the resulting pitch numbers (how close you were to the target note and how steady it was) are stored, locally on your device. The microphone is on only while a Sing drill is running.

## Third-Party Services

MIDITrainer does not integrate with any analytics platforms or advertising networks. Bug reports you choose to send are stored on Google Cloud and MongoDB Atlas. If you use the Cards tab or turn on syncing, that data is stored by Memory Flash.

## Children's Privacy

MIDITrainer does not collect any personal information from anyone, including children under 13.

## Changes to This Policy

If we make changes to this privacy policy, we will update the "Last updated" date above.

## Contact

If you have questions about this privacy policy, you can:
- Open an issue on our [GitHub repository](https://github.com/rednebmas/MIDITrainer)
- Contact the developer through the App Store

## Open Source

MIDITrainer is open source software. You can review the complete source code at:
https://github.com/rednebmas/MIDITrainer
