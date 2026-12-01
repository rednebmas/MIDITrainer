import Combine
import Foundation

/// Where he is in the lesson is kept as it changes, so the lesson opens there again, whether he went back to
/// the list or the app was closed under him.
extension LessonPageModel {
    /// A scroll has come to rest, and is kept, once the page has stayed where it is this long.
    private static let scrollRest = 0.3

    func openAtPlace() {
        let place = book.place
        (page, selection, top) = (place.page, place.bars, place.top)
        focus = selectedSection ?? lesson.sections.first
    }

    func keepPlace() {
        $page.combineLatest($selection).dropFirst().removeDuplicates { $0 == $1 }
            .sink { [weak self] in self?.keep(page: $0, bars: $1) }
            .store(in: &subscriptions)
        scrolls.removeDuplicates().debounce(for: .seconds(Self.scrollRest), scheduler: DispatchQueue.main)
            .sink { [weak self] in self?.rested(at: $0) }
            .store(in: &subscriptions)
    }

    /// The page view says how far down the page it is showing, as it scrolls.
    func scrolled(to top: Double) {
        scrolls.send(top)
    }

    private func rested(at top: Double) {
        self.top = top
        keep(page: page, bars: selection)
    }

    private func keep(page: Int, bars: BarSelection?) {
        book.keep(LessonPlace(page: page, bars: bars, top: top))
    }
}
