import Foundation

/// One thing that happened in a lesson, as it is kept on the device and sent to Memory Flash: a pass through a
/// section, a time through that counts for nothing (bars on repeat, or one he left), or a stretch of time: on a
/// section or a timer, a run of playing, or the lesson open. `body` is the JSON of `LessonPass`, `PartialPass`
/// or `LessonStretch`.
nonisolated struct LessonResult: Codable, Equatable, Identifiable, Sendable {
    enum Kind: String, Codable, Sendable {
        case pass
        case time
    }

    let id: String
    let kind: Kind
    let lessonId: String
    let targetId: String
    /// A pass: when it ended, or when he left it. Time: when the stretch began.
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

    /// Memory Flash takes and gives `at` as an ISO-8601 instant.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let stamp = try container.decode(String.self, forKey: .at)
        guard let at = (try? Self.stampStyle.parse(stamp)) ?? (try? Date.ISO8601FormatStyle().parse(stamp)) else {
            throw DecodingError.dataCorruptedError(forKey: .at, in: container, debugDescription: stamp)
        }
        self.init(
            id: try container.decode(String.self, forKey: .id), kind: try container.decode(Kind.self, forKey: .kind),
            lessonId: try container.decode(String.self, forKey: .lessonId),
            targetId: try container.decode(String.self, forKey: .targetId), at: at,
            device: try container.decode(String.self, forKey: .device), body: try container.decode(String.self, forKey: .body)
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(kind, forKey: .kind)
        try container.encode(lessonId, forKey: .lessonId)
        try container.encode(targetId, forKey: .targetId)
        try container.encode(at.formatted(Self.stampStyle), forKey: .at)
        try container.encode(device, forKey: .device)
        try container.encode(body, forKey: .body)
    }

    private static let stampStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    private enum CodingKeys: String, CodingKey {
        case id, kind, lessonId, targetId, at, device, body
    }

    /// A pass through the whole section, played to its end: the only kind that fills a dot.
    var pass: LessonPass? { kind == .pass ? decoded() : nil }
    var partial: PartialPass? { kind == .pass ? decoded() : nil }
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
    /// How many beats were covered while he played, in a section that has him read ahead.
    var covered: Int? = nil
    /// The voicing he played, in a section that offers more than one. Nil in a pass kept before there were voicings,
    /// which was played in the voicing the page shows (`LessonBook.passes(of:)`).
    var voicing: String? = nil
    /// True when the keyboard played the written notes for him to hear and play along with. Left out when
    /// he played by himself. Such a time through is kept as a `PartialPass`, so it fills no dot on any build.
    var playAlong: Bool? = nil
}

nonisolated struct LessonStretch: Codable, Equatable, Sendable {
    enum Target: String, Codable, Sendable {
        case section
        case timer
        /// A run of keys (`PlayedRuns`), on a section or on `LessonPlayTime.freePlay`.
        case played
        /// The lesson on the screen, with the app in front.
        case open
    }

    let seconds: Double
    let targetKind: Target
}

extension LessonStretch.Target {
    /// Time on a step of the lesson: a section playing or a timer running.
    var isStep: Bool { self == .section || self == .timer }
}
