import Foundation

// Can the tracker follow a sung harmony note while the piano root sounds through the speaker?
// Mixes Sam's recorded voice with the app's own piano samples at several voice-to-piano levels.
// See bleed.sh. Recordings stay local.

let rate = 44_100.0
let intervals = [3, 4, 5, 7, 8, 9, 12]
let levelsDB = [12.0, 6.0, 0.0, -6.0]
let restrikeSeconds = 2.0
let sampleDir = CommandLine.arguments[3]

func rms(_ samples: [Float]) -> Double {
    (samples.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(max(samples.count, 1))).squareRoot()
}

func restruck(root: Int, count: Int) -> [Float]? {
    let path = "\(sampleDir)/p\(root).f32"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let sample = loadFloats(path)
    let period = Int(restrikeSeconds * rate)
    return (0..<count).map { index in
        let offset = index % period
        return offset < sample.count ? sample[offset] : 0
    }
}

struct Trial { let target: Int; let root: Int; let voice: [Float]; let piano: [Float] }

func held(_ frames: [PitchFrame], target: Int) -> SungNoteGrade? {
    var recorder = SungNoteRecorder(targetMidi: target, holdSeconds: 1)
    frames.forEach { recorder.append($0) }
    if case .finished(.held(let grade, _)) = recorder.status { return grade }
    return nil
}

struct Tally {
    var frames = 0, agree = 0, onRoot = 0, cleanHolds = 0, mixedHolds = 0, bothHolds = 0
    var centerShifts: [Double] = []

    mutating func add(clean: [PitchFrame], mixed: [PitchFrame], trial: Trial) {
        for (c, m) in zip(clean, mixed) {
            guard let cleanMidi = c.midi else { continue }
            frames += 1
            guard let mixedMidi = m.midi else { continue }
            if abs(mixedMidi - cleanMidi) <= 0.5 { agree += 1 }
            if abs(mixedMidi - Double(trial.root)) <= 0.5 { onRoot += 1 }
        }
        let cleanGrade = held(clean, target: trial.target)
        let mixedGrade = held(mixed, target: trial.target)
        if cleanGrade != nil { cleanHolds += 1 }
        if mixedGrade != nil { mixedHolds += 1 }
        if let cleanGrade, let mixedGrade {
            bothHolds += 1
            centerShifts.append(abs(mixedGrade.centerCents - cleanGrade.centerCents))
        }
    }
}

let voice = loadFloats(CommandLine.arguments[1])
let notes = pianoNotes(track(loadFloats(CommandLine.arguments[2]), rate: rate))
var trials: [Trial] = []
for note in notes {
    let low = Int((note.start + 0.8) * rate), high = min(Int(note.end * rate), voice.count)
    guard high - low > Int(rate) else { continue }
    let slice = Array(voice[low..<high])
    for interval in intervals {
        for root in [note.target - interval, note.target + interval] where (40...84).contains(root) {
            if let piano = restruck(root: root, count: slice.count) {
                trials.append(Trial(target: note.target, root: root, voice: slice, piano: piano))
            }
        }
    }
}
print("\(trials.count) trials from \(notes.count) sung notes, \(intervals.count) intervals, above and below")

for level in levelsDB {
    var tally = Tally()
    var falseHolds: [Int: Int] = [:]
    for trial in trials {
        let gain = Float(rms(trial.voice) / rms(trial.piano) / pow(10, level / 20))
        let mixed = zip(trial.voice, trial.piano).map { $0 + gain * $1 }
        tally.add(clean: track(trial.voice, rate: rate), mixed: track(mixed, rate: rate), trial: trial)
        if held(track(trial.piano.map { gain * $0 }, rate: rate), target: trial.target) != nil {
            falseHolds[abs(trial.target - trial.root), default: 0] += 1
        }
    }
    print(String(format: "voice %+3.0f dB over piano: tracks the voice on %3.0f%% of voiced frames, the root on %3.0f%%; " +
                 "1 s holds %d clean vs %d mixed; held center shift median %.1fc, max %.1fc; piano alone fakes a hold: %@",
                 level, 100 * Double(tally.agree) / Double(tally.frames), 100 * Double(tally.onRoot) / Double(tally.frames),
                 tally.cleanHolds, tally.mixedHolds, PitchMath.median(tally.centerShifts), tally.centerShifts.max() ?? 0,
                 falseHolds.sorted { $0.key < $1.key }.map { "\($0.key)st×\($0.value)" }.joined(separator: " ") as NSString))
}
