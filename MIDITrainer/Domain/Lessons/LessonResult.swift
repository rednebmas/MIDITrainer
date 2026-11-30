import Foundation

/// One thing that happened in a lesson, as it is kept on the device and sent to Memory Flash: a pass through a
/// section, or a stretch of time spent on a section or a timer. `body` is the JSON of `LessonPass` or `LessonStretch`.
nonisolated struct LessonResult: Codable, Equatable, Identifiable, Sendable {
    enum Kind: String, Codable, Sendable {
        case pass
        case time
    }

    let id: String
    let kind: Kind
    let lessonId: String
    let targetId: String
    /// A pass: when it ended. Time: when the stretch began.
    let at: Date
    let device: String
    let body: String

    init<Body: Encodable>(id: String = UUID().uuidString, kind: Kind, lessonId: String, targetId: String, at: Date, device: String, _ body: Body) {
        self.id = id
        self.kind = kind
        self.lessonId = lessonId
        self.targetId = targetId
        self.at = at
        self.device = device
        self.body = (try? JSONEncoder().encode(body)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    init(id: String, kind: Kind, lessonId: String, targetId: String, at: Date, device: String, body: String) {
        self.id = id
        self.kind = kind
        self.lessonId = lessonId
        self.targetId = targetId
        self.at = at
        self.device = device
        self.body = body
    }

    var pass: LessonPass? { kind == .pass ? decoded() : nil }
    var stretch: LessonStretch? { kind == .time ? decoded() : nil }

    private func decoded<Body: Decodable>() -> Body? {
        try? JSONDecoder().decode(Body.self, from: Data(body.utf8))
    }
}

nonisolated struct LessonPass: Codable, Equatable, Sendable {
    struct Click: Codable, Equatable, Sendable {
        let sound: MetronomeSettings.Sound
        let mutedBeats: [Int]
        let clicksPerBeat: Int
        let test: MetronomeSettings.Test
    }

    let tempo: Int
    let clickOn: Bool
    let share: Double
    let clean: Bool
    /// How far his notes typically landed from the click, in milliseconds. Nil when the click was off.
    let offMs: Double?
    /// The same, signed: negative when he is typically ahead of the click.
    let leadMs: Double?
    let missedBars: [Int]
    let metronome: Click?
}

nonisolated struct LessonStretch: Codable, Equatable, Sendable {
    enum Target: String, Codable, Sendable {
        case section
        case timer
    }

    let seconds: Double
    let targetKind: Target
}
