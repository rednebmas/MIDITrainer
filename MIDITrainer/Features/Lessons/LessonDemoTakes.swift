#if DEBUG
import Combine
import Foundation

/// The times through a demo launch asks for: `LESSON_DEMO_TAKES=1` ends the run once that many have been played
/// to their end, and leaves lit the notes that counted in the last. A screenshot taken any time after shows
/// what that take turned green. A time through left partway is not one of them.
struct LessonDemoTakes {
    private let count: Int

    init?(_ environment: [String: String]) {
        guard let count = environment["LESSON_DEMO_TAKES"].flatMap({ Int($0) }), count > 0 else { return nil }
        self.count = count
    }

    func watch(_ model: LessonPageModel) -> AnyCancellable {
        var left = count
        return model.player.finished.filter { $0.pass.leftAtBar == nil }.sink { [weak model] finished in
            left -= 1
            guard left == 0, let model else { return }
            model.stop()
            model.player.light(Set(finished.pass.verdict.green))
        }
    }
}
#endif
