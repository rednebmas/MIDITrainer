import CoreGraphics
import Foundation

/// One night's lesson as the piano coach hands it over. The format is `piano/lesson-bundle.md` in the brain repo.
nonisolated struct LessonBundle: Codable, Equatable, Identifiable, Sendable {
    static let supportedVersion = 1

    struct PageSize: Codable, Equatable, Sendable {
        let width: Double
        let height: Double

        var aspect: Double { height / width }
    }

    let version: Int
    let id: String
    let date: String
    let title: String
    let minutes: Int
    let pdf: String
    let pages: [PageSize]
    private(set) var sections: [LessonSection]
    let timers: [LessonTimer]

    /// The lesson with each section in the voicing `choice` names for it.
    func voiced(_ choice: (LessonSection) -> String?) -> LessonBundle {
        var voiced = self
        voiced.sections = sections.map { $0.voiced(choice($0)) }
        return voiced
    }

    func section(_ id: String) -> LessonSection? {
        sections.first { $0.id == id }
    }

    func section(after id: String) -> LessonSection? {
        sections.firstIndex { $0.id == id }.flatMap { sections.dropFirst($0 + 1).first }
    }
}

/// A place on a page: fractions of its width and height from the top left, pages counted from 1.
nonisolated struct LessonAnchor: Codable, Equatable, Sendable {
    let page: Int
    let x: Double
    let y: Double
}

nonisolated struct LessonRect: Codable, Equatable, Sendable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double

    init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.singleValueContainer().decode([Double].self)
        guard values.count == 4 else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "a rect is [left, top, width, height]"))
        }
        self.init(x: values[0], y: values[1], width: values[2], height: values[3])
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode([x, y, width, height])
    }

    var maxX: Double { x + width }
    var maxY: Double { y + height }

    func contains(x pointX: Double, y pointY: Double) -> Bool {
        pointX >= x && pointX <= maxX && pointY >= y && pointY <= maxY
    }

    func cgRect(in size: CGSize) -> CGRect {
        CGRect(x: x * size.width, y: y * size.height, width: width * size.width, height: height * size.height)
    }
}

nonisolated struct LessonTimer: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let name: String
    let suggestedSeconds: Int?
    let anchor: LessonAnchor
}
