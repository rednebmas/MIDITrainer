import Foundation

nonisolated struct BugReportClient {
    enum Failure: Error {
        case rejected(status: Int)
    }

    private static let endpoint = URL(string: "https://switchboard-reports-929036391626.us-west1.run.app/reports")!

    private let key: String
    private let session: URLSession

    /// Each key files what is sent under one Switchboard project: bug reports under MIDITrainer, and lesson
    /// questions (`lessonKey`) under the brain, where the piano coach is.
    static let reportKey = "SwitchboardReportKey"
    static let lessonKey = "SwitchboardLessonKey"

    init?(keyNamed name: String = BugReportClient.reportKey, bundle: Bundle = .main, session: URLSession = .shared) {
        guard let key = bundle.object(forInfoDictionaryKey: name) as? String, !key.isEmpty else { return nil }
        self.key = key
        self.session = session
    }

    func send(_ payload: some Encodable) async throws {
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.setValue(key, forHTTPHeaderField: "X-Report-Key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let (_, response) = try await session.upload(for: request, from: JSONEncoder().encode(payload))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 201 else { throw Failure.rejected(status: status) }
    }
}
