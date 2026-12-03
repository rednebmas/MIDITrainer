import Foundation

/// What he has written with the Pencil on one page of a lesson: PencilKit's drawing, in the page's own
/// coordinates (`LessonPageLayout.designWidth` points wide), and when and where it last changed. An empty
/// drawing is a page whose ink was all erased. The newest change of a page wins on every device.
nonisolated struct LessonInkPage: Codable, Equatable, Sendable {
    let lessonId: String
    let page: Int
    let drawing: Data
    let changedAt: Date
    let device: String

    init(lessonId: String, page: Int, drawing: Data, changedAt: Date, device: String) {
        self.lessonId = lessonId
        self.page = page
        self.drawing = drawing
        self.changedAt = Self.toTheMillisecond(changedAt)
        self.device = device
    }

    /// Memory Flash keeps times to the millisecond, so a page that comes back is exactly as old as the one sent.
    private static func toTheMillisecond(_ date: Date) -> Date {
        Date(timeIntervalSince1970: (date.timeIntervalSince1970 * 1000).rounded() / 1000)
    }

    private enum CodingKeys: String, CodingKey {
        case lessonId, page, drawing, changedAt, device
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let stamp = try container.decode(String.self, forKey: .changedAt)
        guard let changedAt = (try? Self.stampStyle.parse(stamp)) ?? (try? Date.ISO8601FormatStyle().parse(stamp)) else {
            throw DecodingError.dataCorruptedError(forKey: .changedAt, in: container, debugDescription: stamp)
        }
        guard let drawing = Data(base64Encoded: try container.decode(String.self, forKey: .drawing)) else {
            throw DecodingError.dataCorruptedError(forKey: .drawing, in: container, debugDescription: "not base64")
        }
        self.init(
            lessonId: try container.decode(String.self, forKey: .lessonId), page: try container.decode(Int.self, forKey: .page),
            drawing: drawing, changedAt: changedAt, device: try container.decodeIfPresent(String.self, forKey: .device) ?? ""
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(lessonId, forKey: .lessonId)
        try container.encode(page, forKey: .page)
        try container.encode(drawing.base64EncodedString(), forKey: .drawing)
        try container.encode(changedAt.formatted(Self.stampStyle), forKey: .changedAt)
        try container.encode(device, forKey: .device)
    }

    private static let stampStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
}
