import Combine
import Foundation

final class CardsModel: ObservableObject {
    enum Session {
        case checking
        case signedOut
        case signedIn
    }

    private struct IncompleteLoad: Error {}
    private static let concurrentRequests = 4

    @Published private(set) var session: Session = .checking
    @Published private(set) var crate = CardsCrate()
    @Published private(set) var streak = 0
    @Published private(set) var isBusy = false
    @Published private(set) var errorMessage: String?
    @Published var email = ""
    @Published var password = ""

    let stage: CardsStage
    private let client = CardsAPIClient()

    init(midiService: MIDIService) {
        stage = CardsStage(midiService: midiService)
        stage.onSessionLost = { [weak self] in
            Task { await self?.confirmSessionLost() }
        }
    }

    var canLogIn: Bool { !isBusy && !email.isEmpty && !password.isEmpty }

    func restoreSession() async {
        guard session == .checking else { return }
        await attempt("Couldn't reach Memory Flash.") {
            try await client.hasSession() ? beginSession() : endSession()
        }
        if session == .checking, !Task.isCancelled { session = .signedOut }
    }

    func logIn() async {
        await attempt("Couldn't log in. Check your email and password.") {
            try await client.logIn(email: email.trimmingCharacters(in: .whitespaces), password: password)
            password = ""
            beginSession()
        }
    }

    /// For features outside Cards whose request was turned away as logged out.
    func recheckSession() async {
        if (try? await client.hasSession()) == false { endSession() }
    }

    func signOut() async {
        await client.signOut()
        endSession()
    }

    func loadCrateIfNeeded() async {
        guard !crate.summariesLoaded else { return }
        await loadCrate()
    }

    func loadCrate() async {
        await attempt("Couldn't load all of your decks.") {
            let courses = try await client.courses()
            crate.shelves = await shelves(for: courses)
            if crate.shelves.count < courses.count { throw IncompleteLoad() }
        }
        await refreshStreak()
        await loadSummaries(of: crate.decks)
        if !Task.isCancelled { crate.summariesLoaded = true }
    }

    func refresh(_ deck: CardsDeck) async {
        await refreshStreak()
        await loadSummaries(of: [deck])
    }

    func createDeck(named name: String, in course: CardsCourse?, newCourseName: String) async -> CardsDeck? {
        var created: CardsDeck?
        await attempt("Couldn't create the deck.") {
            let home = if let course { course } else { try await client.createCourse(named: newCourseName) }
            created = try await client.createDeck(named: name, in: home)
        }
        guard let created else { return nil }
        await loadCrate()
        return crate.decks.first { $0.id == created.id } ?? created
    }

    private func shelves(for courses: [CardsCourse]) async -> [CardsShelf] {
        var decks: [String: [CardsDeck]] = [:]
        await courses.forEachConcurrently(limit: Self.concurrentRequests) { [client] course in
            try? await client.decks(in: course)
        } receive: { course, loaded in
            decks[course.id] = loaded
        }
        return courses.compactMap { course in decks[course.id].map { CardsShelf(course: course, decks: $0) } }
    }

    private func loadSummaries(of decks: [CardsDeck]) async {
        await decks.forEachConcurrently(limit: Self.concurrentRequests) { [client] deck in
            try? await client.deckStats(deck)
        } receive: { deck, stats in
            if let stats { crate.summaries[deck.id] = CardsDeckSummary(stats) }
        }
    }

    private func refreshStreak() async {
        guard let stats = try? await client.userStats() else { return }
        streak = stats.streak()
    }

    private func confirmSessionLost() async {
        let stillSignedIn = (try? await client.hasSession()) ?? true
        if stillSignedIn, stage.recover() { return }
        endSession()
    }

    private func beginSession() {
        session = .signedIn
        stage.warmUp()
    }

    private func endSession() {
        session = .signedOut
        crate = CardsCrate()
        streak = 0
        stage.reset()
    }

    private func attempt(_ failureMessage: String, _ work: () async throws -> Void) async {
        isBusy = true
        errorMessage = nil
        do {
            try await work()
        } catch CardsAPIClient.Failure.unauthorized where session == .signedIn {
            endSession()
        } catch {
            if !Task.isCancelled { errorMessage = failureMessage }
        }
        isBusy = false
    }
}
