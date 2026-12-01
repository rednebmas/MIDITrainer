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

    /// `keepingTime` swaps the track of a click that is already running (a beat silenced, another sound)
    /// and carries on from the next click still to come.
    func start(_ track: ClickTrack, through sink: ClickSink, keepingTime: Bool = false) {
        queue.async {
            self.halt()
            self.playing = (track, sink)
            self.next = keepingTime ? track.firstClick(after: HostClock.now() + sink.lead) : 0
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
    }

    /// Waits for the next click that sounds. A long silent stretch (a test, or silenced beats) is crossed in steps.
    private func scheduleNext() {
        guard let (track, sink) = playing else { return }
        let horizon = next + Self.scanAhead
        let index = (next..<horizon).first { track.click(at: $0) != nil } ?? horizon
        let click = track.click(at: index)
        next = index + (click == nil ? 0 : 1)
        wait(until: track.time(ofClick: index) - sink.lead) { [weak self] late in
            if let click, late < Self.tooLate { sink.play(click) }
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
