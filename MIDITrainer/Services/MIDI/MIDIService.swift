import Combine
import CoreMIDI
import Foundation

protocol MIDIService: AnyObject {
    var availableInputsPublisher: AnyPublisher<[MIDIEndpoint], Never> { get }
    var connectedInputsPublisher: AnyPublisher<[MIDIEndpoint], Never> { get }
    var availableOutputsPublisher: AnyPublisher<[MIDIEndpoint], Never> { get }
    var selectedOutputPublisher: AnyPublisher<MIDIEndpoint?, Never> { get }
    var isScanningPublisher: AnyPublisher<Bool, Never> { get }
    var noteEvents: AnyPublisher<MIDINoteEvent, Never> { get }
    /// Sustain pedal (CC64) changes: true when pressed (value 64 or more).
    var sustainEvents: AnyPublisher<Bool, Never> { get }

    func start()
    func stop()
    func refreshEndpoints()
    func connectInput(_ endpoint: MIDIEndpoint)
    func disconnectInput(_ endpoint: MIDIEndpoint)
    func selectOutput(_ endpoint: MIDIEndpoint?)
    func send(noteOn noteNumber: UInt8, velocity: UInt8, channel: Int)
    func send(noteOff noteNumber: UInt8, channel: Int)
    /// 14-bit pitch bend, 8192 being center.
    func send(pitchBend value: UInt16, channel: Int)

    /// Injects a virtual note event (for on-screen keyboard input)
    func injectNoteEvent(_ event: MIDINoteEvent)
}
