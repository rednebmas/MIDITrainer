import Foundation

// Runs the app's pure singing domain code on real recordings, for comparison with
// SongCoach/spike/vibrato_check.py. See run.sh. Recordings stay local.

let step = PitchTracker.frameStep

func loadFloats(_ path: String) -> [Float] {
    guard let data = FileManager.default.contents(atPath: path) else { fatalError("missing \(path)") }
    return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
}

func track(_ samples: [Float], rate: Double) -> [PitchFrame] {
    PitchTracker(sampleRate: rate).append(samples)
}

func percentile(_ values: [Double], _ share: Double) -> Double {
    let sorted = values.sorted()
    guard !sorted.isEmpty else { return .nan }
    let position = share * Double(sorted.count - 1)
    let low = Int(position)
    let high = min(low + 1, sorted.count - 1)
    return sorted[low] + (sorted[high] - sorted[low]) * (position - Double(low))
}

func summarize(_ name: String, _ frames: [PitchFrame]) {
    let results = WobbleMeter.heldStretches(frames.map(\.midi)).map(WobbleMeter.measure)
    guard !results.isEmpty else { return print("\(name): no held notes") }
    let widths = results.map(\.widthCents)
    let line = String(format: "%-28@ n=%3d  speed %4.1f Hz  width %4.0fc (middle half %.0f-%.0f)",
                      name as NSString, results.count, PitchMath.median(results.map(\.rateHz)),
                      PitchMath.median(widths), percentile(widths, 0.25), percentile(widths, 0.75))
    print(line)
}

func synthetic(rateHz: Double, widthCents: Double, sampleRate: Double) -> [Float] {
    var phase = 0.0
    return (0..<Int(sampleRate * 8)).map { index in
        let time = Double(index) / sampleRate
        let midi = 50 + widthCents / 200 * sin(2 * .pi * rateHz * time)
        phase += 2 * .pi * PitchMath.hz(fromMidi: midi) / sampleRate
        let tone = (1..<8).reduce(0.0) { $0 + sin(Double($1) * phase) / Double($1) } * 0.2
        return sin(2 * .pi * time / 1.6) > -0.9 ? Float(tone) : 0
    }
}

func medianFiltered(_ values: [Double], size: Int) -> [Double] {
    values.indices.map { index in
        let low = max(index - size / 2, 0)
        let high = min(index + size / 2, values.count - 1)
        return PitchMath.median(Array(values[low...high]))
    }
}

struct PianoNote { let target: Int; let start: TimeInterval; let end: TimeInterval }

func pianoNotes(_ frames: [PitchFrame]) -> [PianoNote] {
    let steady = medianFiltered(frames.map { $0.midi ?? 0 }, size: 9)
    var edges = [0]
    for index in 1..<steady.count where abs(steady[index].rounded() - steady[index - 1].rounded()) >= 1 {
        edges.append(index)
    }
    edges.append(steady.count)
    return zip(edges, edges.dropFirst()).compactMap { low, high in
        let target = Int(PitchMath.median(Array(steady[low..<high])).rounded())
        guard target >= 30, Double(high - low) * step >= 0.3 else { return nil }
        return PianoNote(target: target, start: frames[low].time, end: frames[min(high, frames.count - 1)].time)
    }
}

func report(_ label: String, _ centers: [Double]) {
    let abs = centers.map { Swift.abs($0) }
    let mean = abs.reduce(0, +) / Double(abs.count)
    let within = { (limit: Double) in 100 * Double(abs.filter { $0 <= limit }.count) / Double(abs.count) }
    let line = String(format: "%@: %d notes, median %+.0fc, mean abs %.0fc, within 25c %.0f%%, within 50c %.0f%%",
                      label, centers.count, PitchMath.median(centers), mean, within(25), within(50))
    print(line)
}

func reportHolds(voice: [PitchFrame], notes: [PianoNote]) {
    for holdSeconds in [0.5, 1.0] {
        var grades: [(seconds: Double, grade: SungNoteGrade)] = []
        var longest: [Double] = []
        for note in notes {
            var recorder = SungNoteRecorder(targetMidi: note.target, holdSeconds: holdSeconds)
            var detector = HoldDetector(targetMidi: note.target, holdSeconds: .infinity)
            var best = 0.0
            for frame in voice where frame.time >= note.start && frame.time < note.end {
                recorder.append(frame)
                detector.append(frame)
                best = max(best, detector.heldSeconds)
            }
            longest.append(best)
            if case .finished(.held(let grade, let seconds)) = recorder.status { grades.append((seconds, grade)) }
        }
        print(String(format: "%.1f s hold reached within the piano note: %d of %d notes (median %.1f s after the piano); longest in-zone run per note median %.2f s",
                     holdSeconds, grades.count, notes.count, PitchMath.median(grades.map(\.seconds)), PitchMath.median(longest)))
        let wobbles = grades.compactMap(\.grade.wobbleCents)
        print(String(format: "  held-window grades: median |center| %.0fc, median wobble %.0fc (%d measurable)",
                     PitchMath.median(grades.map { abs($0.grade.centerCents) }), PitchMath.median(wobbles), wobbles.count))
    }
}

func noteCenters(voice: [PitchFrame], piano: [PitchFrame]) {
    let notes = pianoNotes(piano)
    var pythonWindow: [Double] = []
    var appGrader: [Double] = []
    var zoneShares: [Double] = []
    var wobbles: [Double] = []
    for note in notes {
        let inside = voice.filter { $0.time >= note.start && $0.time < note.end }
        let settled = inside.filter { $0.time >= note.start + SungNoteGrade.entrySeconds }.compactMap(\.midi)
        if settled.count >= 30 {
            pythonWindow.append(PitchMath.median(settled.map { PitchMath.wrappedSemitones($0, from: Double(note.target)) * 100 }))
        }
        let fromOnset = Array(inside.drop { $0.midi == nil })
        let grade = SungNoteGrade(frames: fromOnset, targetMidi: note.target)
        let spikeCenter = settled.count >= 30 ? pythonWindow.last.map { String(format: "%+4.0f", $0) } ?? "   -" : "   -"
        let appCenter = grade.map { String(format: "%+4.0f", $0.centerCents) } ?? "   -"
        let late = (fromOnset.first?.time ?? note.start) - note.start
        print(String(format: "%6.1fs %-4@ %.1fs  voice +%.2fs  spike %@c  app %@c",
                     note.start, NoteName.label(midiNote: note.target) as NSString, note.end - note.start, late, spikeCenter, appCenter))
        if let grade {
            appGrader.append(grade.centerCents)
            zoneShares.append(grade.zoneShare)
            if let wobble = grade.wobbleCents { wobbles.append(wobble) }
        }
    }
    reportHolds(voice: voice, notes: notes)
    report("note centers, spike's window (0.25 s after piano)", pythonWindow)
    report("note centers, app grader     (0.25 s after voice)", appGrader)
    print(String(format: "app grader: median in-zone share %.0f%%, median per-note wobble %.0fc over %d notes",
                 100 * PitchMath.median(zoneShares), PitchMath.median(wobbles), wobbles.count))
}

let arguments = CommandLine.arguments
guard arguments.count == 4, let rate = Double(arguments[3]) else {
    fatalError("usage: sing_check <voice.f32> <piano.f32> <sampleRate>")
}

print("KNOWN ANSWERS")
summarize("synthetic, no vibrato", track(synthetic(rateHz: 5.5, widthCents: 0, sampleRate: rate), rate: rate))
summarize("synthetic, 5.5 Hz, 60c", track(synthetic(rateHz: 5.5, widthCents: 60, sampleRate: rate), rate: rate))
summarize("synthetic, 6.5 Hz, 150c", track(synthetic(rateHz: 6.5, widthCents: 150, sampleRate: rate), rate: rate))

let clock = Date()
let voiceSamples = loadFloats(arguments[1])
let voice = track(voiceSamples, rate: rate)
let piano = track(loadFloats(arguments[2]), rate: rate)
let audioSeconds = Double(voiceSamples.count) / rate * 2
print(String(format: "\ntracked %.0f s of audio in %.1f s (%.0fx realtime)", audioSeconds, -clock.timeIntervalSinceNow,
             audioSeconds / -clock.timeIntervalSinceNow))

print("\nRECORDINGS")
summarize("piano control", piano)
summarize("Sam, scales", voice)
print("voiced frames: voice \(voice.filter { $0.midi != nil }.count) of \(voice.count), piano \(piano.filter { $0.midi != nil }.count) of \(piano.count)")
print("")
noteCenters(voice: voice, piano: piano)
