import Combine
import UIKit

final class BugReportModel: ObservableObject {
    @Published var text = ""
    @Published private(set) var isSending = false
    @Published private(set) var errorMessage: String?

    @Published var screenshot: UIImage?
    private let client: BugReportClient
    private let onFinish: () -> Void

    init(screenshot: UIImage?, client: BugReportClient, onFinish: @escaping () -> Void) {
        self.screenshot = screenshot
        self.client = client
        self.onFinish = onFinish
    }

    private var payload: BugReportPayload? {
        BugReportPayload(text: text, screenshot: screenshot?.jpegData(compressionQuality: 0.8), appInfo: AppInfo.summary)
    }

    var canSend: Bool { !isSending && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func cancel() {
        onFinish()
    }

    func send() async {
        guard !isSending, let payload else { return }
        isSending = true
        errorMessage = nil
        do {
            try await client.send(payload)
            onFinish()
        } catch {
            errorMessage = "Couldn't send the report. Try again in a moment."
            isSending = false
        }
    }
}
