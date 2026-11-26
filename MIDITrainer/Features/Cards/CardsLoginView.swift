import SwiftUI

struct CardsLoginView: View {
    @ObservedObject var model: CardsModel

    var body: some View {
        Form {
            Section {
                TextField("Email", text: $model.email)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Password", text: $model.password)
                    .textContentType(.password)
                    .onSubmit(logIn)
            } header: {
                Text("Memory Flash account")
            } footer: {
                if let message = model.errorMessage {
                    Text(message).foregroundStyle(.red)
                }
            }
            .listRowBackground(Color(.secondarySystemBackground))

            Section {
                Button(action: logIn) {
                    HStack {
                        Text("Log In")
                        Spacer()
                        if model.isBusy { ProgressView() }
                    }
                }
                .disabled(!model.canLogIn)
            }
            .listRowBackground(Color(.secondarySystemBackground))
        }
        .scrollContentBackground(.hidden)
        .frame(maxWidth: 560)
    }

    private func logIn() {
        guard model.canLogIn else { return }
        Task { await model.logIn() }
    }
}
