import Foundation

/// Where a click sounds. `lead` is how long before its moment the sink must be handed a click.
nonisolated protocol ClickSink: AnyObject, Sendable {
    var lead: TimeInterval { get }
    func play(_ click: MetronomeClick)
    func silence()
}

/// Plays a click track on time. It runs on its own queue, so a busy screen never delays a click.
nonisolated final class Metronome: @unchecked Sendable {
    private static let scanAhead = 64
    private static let tooLate = 0.05
    /// Two tracks on one pulse give the same click times that differ by less than this.
    private static let sameMoment = 0.001

    private let queue = DispatchQueue(label: "com.sambender.miditrainer.metronome", qos: .userInteractive)
    private var timer: DispatchSourceTimer?
    private var playing: (track: ClickTrack, sink: ClickSink)?
    /// The first click not yet handed to the sink.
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

    /// The One has moved to another beat of the pulse that is running. `track` takes over at the first click
    /// not yet handed to the sink, and nothing is silenced, so no click is lost, doubled or cut short.
    func move(to track: ClickTrack) {
        queue.async {
            guard let (old, sink) = self.playing else { return }
            self.timer?.cancel()
            self.playing = (track, sink)
            self.next = track.firstClick(after: old.time(ofClick: self.next) - Self.sameMoment)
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
        wait(until: track.time(ofClick: index) - sink.lead) { [weak self] late in
            if let click, late < Self.tooLate { sink.play(click) }
            self?.next = index + (click == nil ? 0 : 1)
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
