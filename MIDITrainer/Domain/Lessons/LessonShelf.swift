import Foundation

/// A lesson as the Lessons tab lists it.
nonisolated struct LessonSummary: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let date: String
    let title: String
    let minutes: Int
    let pages: Int
    let hash: String
}

/// The Lessons tab's order: tonight's lesson on top, what is coming, then what has been.
nonisolated struct LessonShelf: Equatable, Sendable {
    let featured: LessonSummary?
    let isTonight: Bool
    let comingUp: [LessonSummary]
    let earlier: [LessonSummary]

    init(lessons: [LessonSummary], today: String) {
        let sorted = lessons.sorted { $0.date < $1.date }
        let tonight = sorted.first { $0.date == today }
        let next = sorted.first { $0.date > today }
        let top = tonight ?? next ?? sorted.last
        featured = top
        isTonight = tonight != nil
        comingUp = sorted.filter { $0.date > today && $0.id != top?.id }
        earlier = sorted.filter { $0.date < today && $0.id != top?.id }.reversed()
    }
}
