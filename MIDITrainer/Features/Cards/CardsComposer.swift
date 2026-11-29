import Combine
import UIKit

final class CardsComposer: ObservableObject {
    struct Message: Identifiable {
        let id = UUID()
        let text: String
        let photo: UIImage?
    }

    @Published var deck: CardsDeck?
    @Published var text = ""
    @Published var photo: UIImage?
    @Published var options = CardsDraftOptions()
    @Published var chosen: Set<Int> = []
    @Published private(set) var messages: [Message] = []
    @Published private(set) var draft: CardsDraft?
    @Published private(set) var progress: String?
    @Published private(set) var isSaving = false
    @Published private(set) var errorMessage: String?

    private static let pollInterval: Duration = .seconds(2)
    private let client = CardsAPIClient()
    private var drafting: Task<Void, Never>?

    init(deck: CardsDeck?) {
        self.deck = deck
    }

    private var isBusy: Bool { progress != nil || isSaving }
    private var trimmedText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var canSend: Bool { deck != nil && !isBusy && (!trimmedText.isEmpty || photo != nil) }
    var canRetry: Bool { deck != nil && !isBusy && draft == nil && !messages.isEmpty }
    var canAdd: Bool { deck != nil && !isBusy && !chosenCards.isEmpty }

    var chosenCards: [CardsDraftCard] {
        guard let draft else { return [] }
        return chosen.sorted().map { draft.cards[$0] }
    }

    func send() {
        guard canSend else { return }
        messages.append(Message(text: trimmedText, photo: photo))
        text = ""
        photo = nil
        startDraft()
    }

    func retry() {
        guard canRetry else { return }
        startDraft()
    }

    func toggle(_ index: Int) {
        chosen.formSymmetricDifference([index])
    }

    func cancel() {
        drafting?.cancel()
    }

    func addChosen() async -> Bool {
        guard canAdd, let deck else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            try await client.add(chosenCards, to: deck)
            return true
        } catch {
            errorMessage = Self.message(for: error)
            return false
        }
    }

    private func startDraft() {
        guard let deck else { return }
        draft = nil
        errorMessage = nil
        progress = "Sending…"
        drafting = Task {
            do {
                let draft = try await requestDraft(for: deck)
                chosen = draft.usableCards
                self.draft = draft
            } catch {
                if !Task.isCancelled { errorMessage = Self.message(for: error) }
            }
            progress = nil
        }
    }

    private var request: CardsDraftRequest {
        let photo = messages.last { $0.photo != nil }?.photo
        return CardsDraftRequest(
            messages: messages.map(\.text).filter { !$0.isEmpty },
            options: options,
            image: photo.flatMap(CardsPhoto.dataURL)
        )
    }

    private func requestDraft(for deck: CardsDeck) async throws -> CardsDraft {
        let job = try await client.startDraft(request, for: deck)
        while true {
            let status = try await client.draftJob(job, for: deck)
            if let draft = status.song { return draft }
            progress = status.stage == .building ? "Almost done…" : "Working out the cards. This usually takes about a minute."
            try await Task.sleep(for: Self.pollInterval)
        }
    }

    private static func message(for error: Error) -> String {
        switch error {
        case CardsAPIClient.Failure.rejected(_, let message?): message
        case CardsAPIClient.Failure.unauthorized: "Memory Flash signed you out. Log in again from the Cards tab."
        default: "Couldn't reach Memory Flash. Try again."
        }
    }
}
