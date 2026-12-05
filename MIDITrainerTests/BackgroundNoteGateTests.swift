import Combine
import CoreMIDI
import UIKit
import XCTest
@testable import MIDITrainer

@MainActor
final class BackgroundNoteGateTests: XCTestCase {
    private var client = MIDIClientRef()
    private var keyboard = MIDIEndpointRef()
    private var received: [MIDINoteEvent] = []
    private var played: [MIDINoteEvent] = []
    private var commands: [UInt8] = []
    private var subscriptions: Set<AnyCancellable> = []
    private let adapter = CoreMIDIAdapter()

    override func setUp() async throws {
        let status = MIDIClientCreate("BackgroundNoteGateTests" as CFString, nil, nil, &client)
        try XCTSkipUnless(status == noErr, "The Simulator's MIDI server can't be reached (\(status))")
        XCTAssertEqual(MIDISourceCreate(client, "Gate Test Keyboard" as CFString, &keyboard), noErr)
        adapter.start()
        let endpoint = try XCTUnwrap(adapter.availableInputs.first { $0.name == "Gate Test Keyboard" })
        adapter.connectInput(endpoint)
        adapter.noteEvents.receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.received.append($0) }
            .store(in: &subscriptions)
        adapter.playedNotes.receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.played.append($0) }
            .store(in: &subscriptions)
        adapter.commandPresses.receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.commands.append($0) }
            .store(in: &subscriptions)
    }

    override func tearDown() async throws {
        MIDIClientDispose(client)
    }

    func testInTheBackgroundFeaturesMissNoteOnsButPlayThroughHearsEverything() async throws {
        try await play([0x90, 60, 100])
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        try await play([0x90, 62, 100])
        try await play([0x80, 60, 0])
        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        try await play([0x90, 64, 100])

        let everything: [MIDINoteEvent] = [
            .noteOn(noteNumber: 60, velocity: 100),
            .noteOn(noteNumber: 62, velocity: 100),
            .noteOff(noteNumber: 60),
            .noteOn(noteNumber: 64, velocity: 100)
        ]
        XCTAssertEqual(played, everything)
        XCTAssertEqual(received, everything.filter { $0 != .noteOn(noteNumber: 62, velocity: 100) })
    }

    func testACommandKeyIsNeverANoteAndItsPressIsToldInFrontAndBehind() async throws {
        adapter.claim(commandKeys: [21])
        try await play([0x90, 21, 100])
        try await play([0x80, 21, 0])
        try await play([0x90, 60, 100])
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        try await play([0x90, 21, 100])
        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)

        XCTAssertEqual(commands, [21, 21])
        XCTAssertEqual(received, [.noteOn(noteNumber: 60, velocity: 100)])
        XCTAssertEqual(played.count, 4, "the keyboard's own sound and the recording still hear every key")

        adapter.claim(commandKeys: [])
        try await play([0x90, 21, 100])
        XCTAssertEqual(commands, [21, 21])
        XCTAssertEqual(received.last, .noteOn(noteNumber: 21, velocity: 100), "a key he gave no job to is a note again")
    }

    private func play(_ bytes: [UInt8]) async throws {
        var packets = MIDIPacketList()
        let packet = MIDIPacketListInit(&packets)
        MIDIPacketListAdd(&packets, 1024, packet, 0, bytes.count, bytes)
        XCTAssertEqual(MIDIReceived(keyboard, &packets), noErr)
        try await Task.sleep(for: .milliseconds(200))
    }
}
