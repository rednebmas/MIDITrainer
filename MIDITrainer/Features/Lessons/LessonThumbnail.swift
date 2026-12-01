import SwiftUI

/// A small picture of one page of a lesson, for the list and the page strip.
struct LessonThumbnail: View {
    @EnvironmentObject private var library: LessonLibrary
    let lessonId: String
    var page = 1
    let width: CGFloat
    @State private var image: UIImage?

    var body: some View {
        Color.white
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            .sheetColors()
            .task(id: library.lessons.first { $0.id == lessonId }?.hash) {
                guard let lesson = library.lessons.first(where: { $0.id == lessonId }) else { return }
                image = await picture(of: lesson, in: library.store)
            }
    }
}

extension LessonThumbnail {
    /// Drawn off the main thread, so a list of lessons scrolls while its pictures arrive.
    @concurrent
    private nonisolated func picture(of lesson: LessonSummary, in store: LessonStore) async -> UIImage? {
        LessonPages.thumbnail(of: lesson, page: page, width: width * 2, in: store)
    }
}

enum LessonDates {
    private static let stored: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    /// "2026-11-29" as "Sun Nov 29".
    static func short(_ date: String) -> String {
        stored.date(from: date).map(short) ?? date
    }

    static func short(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()).replacingOccurrences(of: ",", with: "")
    }
}
