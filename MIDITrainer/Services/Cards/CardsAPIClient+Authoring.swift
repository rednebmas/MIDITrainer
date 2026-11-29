import Foundation

extension CardsAPIClient {
    func createCourse(named name: String) async throws -> CardsCourse {
        struct Response: Decodable { let course: CardsCourse }
        return try await post(Response.self, "courses", ["name": name]).course
    }

    func createDeck(named name: String, in course: CardsCourse) async throws -> CardsDeck {
        struct Response: Decodable { let deck: CardsDeck }
        return try await post(Response.self, "decks", ["courseId": course.id, "name": name]).deck
    }

    func startDraft(_ request: CardsDraftRequest, for deck: CardsDeck) async throws -> String {
        struct Response: Decodable { let jobId: String }
        return try await post(Response.self, "decks/\(deck.id)/generate-cards", request).jobId
    }

    func draftJob(_ id: String, for deck: CardsDeck) async throws -> CardsDraftJob {
        try await get(CardsDraftJob.self, "decks/\(deck.id)/generate-cards/\(id)")
    }

    func add(_ cards: [CardsDraftCard], to deck: CardsDeck) async throws {
        struct Response: Decodable {}
        _ = try await post(Response.self, "decks/\(deck.id)/generated-cards", ["cards": cards])
    }
}
