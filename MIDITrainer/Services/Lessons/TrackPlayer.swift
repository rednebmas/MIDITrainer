import Foundation

/// Where a track sounds. `lead` is how long before its moment the sink must be handed a sound.
nonisolated protocol TrackSink<Sound>: AnyObject, Sendable {
    associatedtype Sound

    var lead: TimeInterval { get }
    /// Called as a run of sounds begins, before the first is handed over.
    @MainActor func wake()
    func play(_ sound: Sound)
    func silence()
}

extension TrackSink {
    @MainActor func wake() {}
}

/// Plays a track on time. It runs on its own queue, so a busy screen never delays a sound.
nonisolated final class TrackPlayer<Track: TimedTrack>: @unchecked Sendable {
    typealias Sink = any TrackSink<Track.Sound>

    private let scanAhead = 64
    private let tooLate = 0.05

    private let queue = DispatchQueue(label: "com.sambender.miditrainer.\(Track.self)", qos: .userInteractive)
    private var timer: DispatchSourceTimer?
    private var playing: (track: Track, sink: Sink)?
    private var next = 0
    /// The beat after the last sound handed to the sink. Nothing before it is handed over again.
    private var handed = 0.0

    /// `keepingTime` swaps the track of a run that is already going (a beat silenced, another sound,
    /// another tempo) for one on the same beats, and carries on from the next sound still to come. While
    /// it goes to the same kind of sink, a sound already handed over still sounds and is not played twice.
    /// Another kind of sink starts with the first sound it still has time for.
    func start(_ track: Track, through sink: Sink, keepingTime: Bool = false) {
        queue.async {
            let carriesOn = keepingTime && self.playing.map { type(of: $0.sink) == type(of: sink) } == true
            if carriesOn { self.timer?.cancel() } else { self.halt() }
            self.playing = (track, sink)
            let toCome = max(track.first(after: HostClock.now()), track.first(fromBeat: self.handed))
            self.next = keepingTime ? toCome : 0
            self.scheduleNext()
        }
    }

    func stop() {
        queue.async { self.halt() }
    }

    private func halt() {
        timer?.cancel()
        timer = nil
        playing?.sink.silence()
        playing = nil
        handed = 0
    }

    /// Waits for the next sound. A long silent stretch (a test, or silenced beats) is crossed in steps.
    private func scheduleNext() {
        guard let (track, sink) = playing else { return }
        let horizon = next + scanAhead
        let index = (next..<horizon).first { track.sound(at: $0) != nil } ?? horizon
        let sound = track.sound(at: index)
        next = index + (sound == nil ? 0 : 1)
        wait(until: track.time(of: index) - sink.lead) { [weak self, tooLate] late in
            if let sound, late < tooLate {
                sink.play(sound)
                self?.handed = track.beat(of: index + 1)
            }
            self?.scheduleNext()
        }
    }

    private func wait(until time: TimeInterval, then act: @escaping (TimeInterval) -> Void) {
        timer = queue.strictTimer(after: max(time - HostClock.now(), 0)) { act(HostClock.now() - time) }
    }
}

nonisolated extension DispatchQueue {
    /// Runs `act` on this queue once, `seconds` from now and no later than the system can help: a plain
    /// `asyncAfter` may run a twentieth of the wait late, which is heard. Cancelling the timer calls it off.
    func strictTimer(after seconds: TimeInterval, _ act: @escaping () -> Void) -> DispatchSourceTimer {
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: self)
        timer.schedule(deadline: .now() + seconds, leeway: .nanoseconds(0))
        timer.setEventHandler(handler: act)
        timer.resume()
        return timer
    }
}
