import Foundation

/// Where a click sounds. `lead` is how long before its moment the sink must be handed a click.
nonisolated protocol ClickSink: AnyObject, Sendable {
    var lead: TimeInterval { get }
    /// Called as a run of clicks begins, before the first is handed over.
    @MainActor func wake()
    func play(_ click: MetronomeClick)
    func silence()
}

extension ClickSink {
    @MainActor func wake() {}
}

/// Plays a click track on time. It runs on its own queue, so a busy screen never delays a click.
nonisolated final class Metronome: @unchecked Sendable {
    private static let scanAhead = 64
    private static let tooLate = 0.05

    private let queue = DispatchQueue(label: "com.sambender.miditrainer.metronome", qos: .userInteractive)
    private var timer: DispatchSourceTimer?
    private var playing: (track: ClickTrack, sink: ClickSink)?
    private var next = 0
    /// The beat after the last click handed to the sink. Nothing before it is handed over again.
    private var handed = 0.0

    /// `keepingTime` swaps the track of a click that is already running (a beat silenced, another sound,
    /// another tempo) for one on the same beats, and carries on from the next click still to come. While
    /// the sound comes from the same kind of sink, a click already handed over still sounds and is not
    /// played twice. Another kind of sink starts with the first click it still has time for.
    func start(_ track: ClickTrack, through sink: ClickSink, keepingTime: Bool = false) {
        queue.async {
            let carriesOn = keepingTime && self.playing.map { type(of: $0.sink) == type(of: sink) } == true
            if carriesOn { self.timer?.cancel() } else { self.halt() }
            self.playing = (track, sink)
            let toCome = max(track.firstClick(after: HostClock.now()), track.firstClick(fromBeat: self.handed))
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

    /// Waits for the next click that sounds. A long silent stretch (a test, or silenced beats) is crossed in steps.
    private func scheduleNext() {
        guard let (track, sink) = playing else { return }
        let horizon = next + Self.scanAhead
        let index = (next..<horizon).first { track.click(at: $0) != nil } ?? horizon
        let click = track.click(at: index)
        next = index + (click == nil ? 0 : 1)
        wait(until: track.time(ofClick: index) - sink.lead) { [weak self] late in
            if let click, late < Self.tooLate {
                sink.play(click)
                self?.handed = track.beat(ofClick: index + 1)
            }
            self?.scheduleNext()
        }
    }

    private func wait(until time: TimeInterval, then act: @escaping (TimeInterval) -> Void) {
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        let delay = max(time - HostClock.now(), 0)
        timer.schedule(deadline: .now() + delay, leeway: .nanoseconds(0))
        timer.setEventHandler { act(HostClock.now() - time) }
        self.timer = timer
        timer.resume()
    }
}
