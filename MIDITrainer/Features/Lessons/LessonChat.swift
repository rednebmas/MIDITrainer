import Combine
import Foundation

/// The "Ask Claude" box. A message goes to Switchboard, where a session in the brain project answers it or
/// changes the lesson; nothing in the app calls a model.
final class LessonChat: ObservableObject {
    @Published var text = ""
    @Published private(set) var sent: String?
    @Published private(set) var isSending = false
    @Published private(set) var failed = false

    private let client: BugReportClient

    init?(client: BugReportClient? = BugReportClient(keyNamed: BugReportClient.lessonKey)) {
        guard let client else { return nil }
        self.client = client
    }

    var canSend: Bool {
        !isSending && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func send(about context: LessonQuestion.Context) async {
        guard canSend, let question = LessonQuestion(text, context: context, appInfo: AppInfo.summary) else { return }
        let asked = text
        isSending = true
        failed = false
        do {
            try await client.send(question)
            sent = asked
            text = ""
        } catch {
            failed = true
        }
        isSending = false
    }
}
