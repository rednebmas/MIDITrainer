import Foundation

struct CardsAPIClient {
    enum Failure: Error {
        case unauthorized
        case rejected(status: Int, message: String?)
    }

    private let cookies = CardsCookieJar()
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        return URLSession(configuration: configuration)
    }()

    func logIn(email: String, password: String) async throws {
        let body = try JSONEncoder().encode(["email": email, "password": password])
        _ = try await send("auth/log-in", method: "POST", body: body)
    }

    func hasSession() async throws -> Bool {
        do {
            _ = try await send("auth/me")
            return true
        } catch Failure.unauthorized {
            return false
        }
    }

    /// Whether a Memory Flash login is kept on this device. Asked before a request that someone who has never
    /// logged in should not cause.
    func hasStoredLogin() async -> Bool {
        await !cookies.header(for: CardsServer.api).isEmpty
    }

    func signOut() async {
        _ = try? await send("auth/sign-out")
        await cookies.clear()
    }

    func userStats() async throws -> CardsUserStats {
        struct Response: Decodable { let userStats: CardsUserStats }
        return try await get(Response.self, "auth/me").userStats
    }

    func courses() async throws -> [CardsCourse] {
        struct Response: Decodable { let courses: [CardsCourse] }
        return try await get(Response.self, "courses").courses
    }

    func decks(in course: CardsCourse) async throws -> [CardsDeck] {
        struct Response: Decodable { let decks: [CardsDeck] }
        return try await get(Response.self, "courses/\(course.id)").decks
    }

    func deckStats(_ deck: CardsDeck) async throws -> CardsDeckStats {
        try await get(CardsDeckStats.self, "decks/\(deck.id)/stats")
    }

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
            guard let date = (try? fractional.parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text)) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: text))
            }
            return date
        }
        return decoder
    }()

    func get<Response: Decodable>(_ type: Response.Type, _ path: String, query: [URLQueryItem] = []) async throws -> Response {
        try Self.decoder.decode(type, from: await send(path, query: query))
    }

    func post<Response: Decodable>(_ type: Response.Type, _ path: String, _ body: some Encodable) async throws -> Response {
        try Self.decoder.decode(type, from: await send(path, method: "POST", body: JSONEncoder().encode(body)))
    }

    private func send(_ path: String, query: [URLQueryItem] = [], method: String = "GET", body: Data? = nil) async throws -> Data {
        let endpoint = CardsServer.api.appending(path: path)
        let url = query.isEmpty ? endpoint : endpoint.appending(queryItems: query)
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.allHTTPHeaderFields = await cookies.header(for: url)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(TimeZone.current.identifier, forHTTPHeaderField: "User-Time-Zone")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw Failure.rejected(status: 0, message: nil) }
        await cookies.store(from: http, for: url)
        switch http.statusCode {
        case 200..<300: return data
        case 401, 403: throw Failure.unauthorized
        default: throw Failure.rejected(status: http.statusCode, message: Self.message(in: data))
        }
    }

    private static func message(in data: Data) -> String? {
        struct Rejection: Decodable { let msg: String }
        return (try? JSONDecoder().decode(Rejection.self, from: data))?.msg
    }
}
