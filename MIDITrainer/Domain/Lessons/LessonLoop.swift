import Foundation

/// The grid a section is played on: a count-in bar, then the same stretch of music over and over with no gap.
/// "Loop beats" count from the first One; "section beats" are the places written in the bundle.
nonisolated struct LessonLoop: Equatable, Sendable {
    let tempo: Double
    let beatsPerBar: Double
    /// The section beat the loop begins on: 0, or the start of the first bar on repeat.
    let firstBeat: Double
    /// Beats in one time through.
    let length: Double
    /// When the first One after the count-in falls, on `HostClock`.
    let firstOne: TimeInterval

    var secondsPerBeat: Double { 60 / tempo }
    var countInBeats: Double { beatsPerBar }
    var start: TimeInterval { firstOne - countInBeats * secondsPerBeat }

    init(tempo: Double, beatsPerBar: Double, firstBeat: Double = 0, length: Double, startingAt start: TimeInterval) {
        self.tempo = tempo
        self.beatsPerBar = beatsPerBar
        self.firstBeat = firstBeat
        self.length = length
        firstOne = start + beatsPerBar * 60 / tempo
    }

    /// The same grid, begun this many beats later.
    func delayed(byBeats beats: Double) -> LessonLoop {
        LessonLoop(tempo: tempo, beatsPerBar: beatsPerBar, firstBeat: firstBeat, length: length, startingAt: start + beats * secondsPerBeat)
    }

    func delayed(byBars bars: Int) -> LessonLoop {
        delayed(byBeats: Double(bars) * beatsPerBar)
    }

    /// The same grid at another tempo, left on the beat it is on at `time`: only the beats after it come
    /// closer together or further apart.
    func retimed(to tempo: Double, at time: TimeInterval) -> LessonLoop {
        let sinceStart = (loopBeat(at: time) + countInBeats) * 60 / tempo
        return LessonLoop(tempo: tempo, beatsPerBar: beatsPerBar, firstBeat: firstBeat, length: length, startingAt: time - sinceStart)
    }

    func loopBeat(at time: TimeInterval) -> Double {
        (time - firstOne) / secondsPerBeat
    }

    func time(ofLoopBeat beat: Double) -> TimeInterval {
        firstOne + beat * secondsPerBeat
    }

    /// Which time through `loopBeat` falls in, from 0. Negative during the count-in.
    func pass(atLoopBeat beat: Double) -> Int {
        Int((beat / length).rounded(.down))
    }

    func sectionBeat(ofLoopBeat beat: Double) -> Double {
        firstBeat + beat - Double(pass(atLoopBeat: beat)) * length
    }

    func beats(_ seconds: TimeInterval) -> Double {
        seconds / secondsPerBeat
    }
}
