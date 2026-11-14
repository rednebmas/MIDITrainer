import SwiftUI

struct BugReportView: View {
    @ObservedObject var model: BugReportModel
    @FocusState private var isDescribing: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("What happened?") {
                    TextEditor(text: $model.text)
                        .frame(minHeight: 120)
                        .focused($isDescribing)
                }

                if let errorMessage = model.errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }

                if let screenshot = model.screenshot {
                    Section("Screenshot") {
                        Image(uiImage: screenshot)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 320)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle("Report a Bug")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: model.cancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    sendButton
                }
            }
            .disabled(model.isSending)
            .onAppear { isDescribing = true }
        }
    }

    @ViewBuilder
    private var sendButton: some View {
        if model.isSending {
            ProgressView()
        } else {
            Button("Send") {
                Task { await model.send() }
            }
            .disabled(!model.canSend)
        }
    }
}
