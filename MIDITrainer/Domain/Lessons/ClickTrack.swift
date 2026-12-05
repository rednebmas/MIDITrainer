import Foundation

nonisolated struct MetronomeClick: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case one
        case beat
        case offbeat
    }

    let time: TimeInterval
    let kind: Kind
    /// 0 to 1; a fading click gets quieter.
    let level: Double
}

/// Every click of one run, worked out from the grid and the metronome's settings.
nonisolated struct ClickTrack: Equatable, Sendable {
    private static let dropoutBars = 2
    private static let fadeBars = 4

    private(set) var start: TimeInterval
    let tempo: Double
    /// Beats of count-in before the music's first One, clicked in full whatever beats are silenced after it.
    let countInBeats: Int
    /// The bar the music is written in, which the tests count in.
    let beatsPerBar: Int
    let pattern: [Bool]
    let clicksPerBeat: Int
    let test: MetronomeSettings.Test

    init(loop: LessonLoop, settings: MetronomeSettings) {
        start = loop.start
        tempo = loop.tempo
        countInBeats = Int(loop.countInBeats.rounded())
        beatsPerBar = max(Int(loop.beatsPerBar.rounded()), 1)
        pattern = settings.pattern(forBeats: beatsPerBar)
        clicksPerBeat = settings.clicksPerBeat
        test = settings.test
    }

    /// The metronome by itself: no count-in and no music.
    init(freeRunningFrom start: TimeInterval, tempo: Int, beatsPerBar: Int, settings: MetronomeSettings) {
        self.start = start
        self.tempo = Double(tempo)
        countInBeats = 0
        self.beatsPerBar = beatsPerBar
        pattern = settings.pattern(forBeats: beatsPerBar)
        clicksPerBeat = settings.clicksPerBeat
        test = settings.test == .countIn ? .none : settings.test
    }

    func time(ofClick index: Int) -> TimeInterval {
        start + Double(index) * 60 / tempo / Double(clicksPerBeat)
    }

    func firstClick(after time: TimeInterval) -> Int {
        firstClick(fromBeat: beat(at: time))
    }

    /// Beats are counted from the start of the count-in, and stay the same when the clicks on each change.
    func beat(at time: TimeInterval) -> Double {
        (time - start) * tempo / 60
    }

    func beat(ofClick index: Int) -> Double {
        Double(index) / Double(clicksPerBeat)
    }

    func firstClick(fromBeat beat: Double) -> Int {
        max(Int((beat * Double(clicksPerBeat)).rounded(.up)), 0)
    }

    /// These clicks, left on the beat `old` is on at `time`. Another tempo then only brings the clicks after
    /// it closer together or puts them further apart, and never moves the click to another beat of the bar.
    func keepingPlace(of old: ClickTrack, at time: TimeInterval) -> ClickTrack {
        var track = self
        track.start = time - old.beat(at: time) * 60 / tempo
        return track
    }

    /// The click at `index`, counted from the start of the count-in, or nil where it is silent.
    func click(at index: Int) -> MetronomeClick? {
        let beat = index / clicksPerBeat
        let isOffbeat = index % clicksPerBeat != 0
        guard let (kind, level) = sound(ofBeat: beat), level > 0 else { return nil }
        return MetronomeClick(time: time(ofClick: index), kind: isOffbeat ? .offbeat : kind, level: level)
    }

    private func sound(ofBeat beat: Int) -> (MetronomeClick.Kind, Double)? {
        guard beat >= countInBeats else { return (beat == 0 ? .one : .beat, 1) }
        let played = beat - countInBeats
        let place = played % pattern.count
        guard pattern[place] else { return nil }
        return (place == 0 ? .one : .beat, level(inBar: played / beatsPerBar))
    }

    private func level(inBar bar: Int) -> Double {
        switch test {
        case .none: 1
        case .countIn: 0
        case .dropout: bar % (2 * Self.dropoutBars) < Self.dropoutBars ? 1 : 0
        case .fading: max(0, 1 - Double(bar) / Double(Self.fadeBars))
        }
    }
}
