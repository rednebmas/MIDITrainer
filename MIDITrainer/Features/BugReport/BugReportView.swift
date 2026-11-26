import PhotosUI
import SwiftUI

struct BugReportView: View {
    @ObservedObject var model: BugReportModel
    @FocusState private var isDescribing: Bool
    @State private var pickedPhoto: PhotosPickerItem?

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

                Section("Screenshot") {
                    if let screenshot = model.screenshot {
                        Image(uiImage: screenshot)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 320)
                            .frame(maxWidth: .infinity)
                    }
                    PhotosPicker(model.screenshot == nil ? "Add Screenshot" : "Replace Screenshot", selection: $pickedPhoto, matching: .images)
                    if model.screenshot != nil {
                        Button("Remove Screenshot", role: .destructive) { model.screenshot = nil }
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
            .task(id: pickedPhoto) { await loadPickedPhoto() }
        }
    }

    private func loadPickedPhoto() async {
        guard let data = try? await pickedPhoto?.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else { return }
        model.screenshot = image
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
