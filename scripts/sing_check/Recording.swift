import Foundation

// Shared by the sing_check tools: loading decoded recordings and finding the piano notes.

let step = PitchTracker.frameStep

func loadFloats(_ path: String) -> [Float] {
    guard let data = FileManager.default.contents(atPath: path) else { fatalError("missing \(path)") }
    return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
}

func track(_ samples: [Float], rate: Double) -> [PitchFrame] {
    PitchTracker(sampleRate: rate).append(samples)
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
