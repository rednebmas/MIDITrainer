import Combine
import UIKit

/// What he writes with the Pencil on the lesson open: each page's drawing, kept the moment it changes and sent on
/// to his other device, the pen he writes with, and whether the ink shows. A drawing is PencilKit's data, which
/// this never reads; empty data is a page with nothing on it.
final class LessonPencil: ObservableObject {
    enum Ink: String, CaseIterable {
        case pencil, red, orange, green, blue, purple
    }

    @Published private(set) var pages: [Int: LessonInkPage] = [:]
    @Published private(set) var ink = Ink.pencil
    @Published private(set) var isErasing = false
    @Published private(set) var isHidden = false
    /// When he last lifted the Pencil or changed how it writes.
    @Published private(set) var touchedAt: Date?

    private static let sendDelay = Duration.seconds(2)

    private let lessonId: String
    private let repository: LessonInkRepository?
    private let sync: LessonInkSync?
    private let device: String
    private var earlier: [Int: [Data]] = [:]
    private var sending: Task<Void, Never>?

    /// With no repository nothing is kept, as in a test or a preview.
    init(lessonId: String = "", repository: LessonInkRepository? = nil, sync: LessonInkSync? = nil, device: String = UIDevice.current.name) {
        self.lessonId = lessonId
        self.repository = repository
        self.sync = sync
        self.device = device
        reload()
    }

    func drawing(onPage page: Int) -> LessonInkPage? {
        pages[page]
    }

    /// He changed the page with the Pencil.
    func keep(_ drawing: Data, onPage page: Int) {
        earlier[page, default: []].append(pages[page]?.drawing ?? Data())
        save(drawing, onPage: page)
    }

    func canUndo(onPage page: Int) -> Bool {
        !(earlier[page] ?? []).isEmpty
    }

    func undo(onPage page: Int) {
        guard let drawing = earlier[page]?.popLast() else { return }
        save(drawing, onPage: page)
        touched()
    }

    func lifted() {
        touched()
    }

    func toggleEraser() {
        isErasing.toggle()
        touched()
    }

    func pick(_ ink: Ink) {
        self.ink = ink
        isErasing = false
        touched()
    }

    func toggleHidden() {
        isHidden.toggle()
        touched()
    }

    /// Sends what is waiting and takes in what his other device wrote.
    func exchange() {
        guard let sync else { return }
        Task { [weak self, sync] in
            let taken = await sync.sync().filter { $0.lessonId == self?.lessonId }
            guard let self, !taken.isEmpty else { return }
            taken.forEach { earlier[$0.page] = nil }
            reload()
        }
    }

    private func save(_ drawing: Data, onPage page: Int) {
        let kept = LessonInkPage(lessonId: lessonId, page: page, drawing: drawing, changedAt: Date(), device: device)
        pages[page] = kept
        try? repository?.save(kept)
        sendSoon()
    }

    /// Strokes come one after another, so the page is sent once he pauses.
    private func sendSoon() {
        sending?.cancel()
        sending = Task { [weak self] in
            try? await Task.sleep(for: Self.sendDelay)
            guard !Task.isCancelled else { return }
            self?.exchange()
        }
    }

    private func touched() {
        touchedAt = Date()
    }

    private func reload() {
        let kept = (try? repository?.pages(ofLesson: lessonId)) ?? []
        pages = Dictionary(kept.map { ($0.page, $0) }, uniquingKeysWith: { $1 })
    }
}
