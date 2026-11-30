import Foundation

/// The part of a line of music that one beat takes up, on every staff of the line.
nonisolated struct LessonColumn: Codable, Equatable, Sendable {
    let beat: Double
    let page: Int
    let rect: LessonRect
}

nonisolated extension [LessonColumn] {
    /// The columns covered when the music is on `beat` and the section hides `count` beats: that beat's and
    /// the ones after it, going round to the first when the music repeats. He has to have read them already.
    func covered(atBeat beat: Double, count: Int) -> [LessonColumn] {
        guard let current = lastIndex(where: { $0.beat <= beat }) else { return [] }
        return (0..<Swift.min(count, self.count)).map { self[(current + $0) % self.count] }
    }
}

nonisolated extension LessonRect {
    private static let touching = 0.0001

    /// Rects that sit level and touch, joined into one: a run of bars or of beats along a line of music.
    static func runs(of rects: [LessonRect]) -> [LessonRect] {
        rects.sorted { ($0.y, $0.x) < ($1.y, $1.x) }.reduce(into: []) { runs, rect in
            guard let last = runs.last, last.y == rect.y, rect.x <= last.maxX + touching else { return runs.append(rect) }
            runs[runs.count - 1] = LessonRect(x: last.x, y: last.y, width: Swift.max(last.maxX, rect.maxX) - last.x, height: last.height)
        }
    }
}
