import Combine
import Foundation

/// The learning deck as the app sees it right now. Re-read when an import file is taken in and
/// when a sync brings another device's deck.
final class LearningDeckStore: ObservableObject {
    @Published private(set) var library = LearningLibrary.empty

    private let repository: LearningDeckRepository
    private let importer: LearningDeckImporter
    private var cancellables: Set<AnyCancellable> = []

    init(repository: LearningDeckRepository = .live(), directory: URL = LearningDeckImporter.documents) {
        self.repository = repository
        importer = LearningDeckImporter(directory: directory, repository: repository)
        importPending()
        reload()
        NotificationCenter.default.publisher(for: .practiceHistoryDidChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.reload() }
            .store(in: &cancellables)
    }

    func importPending() {
        if importer.importPending() { reload() }
    }

    private func reload() {
        let latest = LearningLibrary(deck: (try? repository.latest()) ?? .empty)
        if latest != library { library = latest }
    }
}
