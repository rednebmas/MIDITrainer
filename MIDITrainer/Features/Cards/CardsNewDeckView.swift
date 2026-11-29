import SwiftUI

struct CardsNewDeckView: View {
    @ObservedObject var model: CardsModel
    @ObservedObject var composer: CardsComposer
    @State private var name = ""
    @State private var course: CardsCourse?
    @State private var courseName = "My Songs"
    @FocusState private var isNaming: Bool
    @Environment(\.dismiss) private var dismiss

    private var courses: [CardsCourse] { model.crate.editableShelves.map(\.course) }

    var body: some View {
        Form {
            Section("Deck") {
                TextField("Name", text: $name)
                    .focused($isNaming)
                    .onSubmit(create)
            }
            Section {
                if !courses.isEmpty {
                    Picker("Course", selection: $course) {
                        ForEach(courses) { Text($0.name).tag(Optional($0)) }
                        Text("New Course").tag(CardsCourse?.none)
                    }
                }
                if course == nil {
                    TextField("Course name", text: $courseName)
                }
            } footer: {
                if let message = model.errorMessage {
                    Text(message).foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("New Deck")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if model.isBusy { ProgressView() } else { Button("Create", action: create).disabled(!canCreate) }
            }
        }
        .onAppear {
            course = composer.deck.flatMap(model.crate.course) ?? courses.first
            isNaming = true
        }
    }

    private var canCreate: Bool {
        !model.isBusy && !trimmed(name).isEmpty && (course != nil || !trimmed(courseName).isEmpty)
    }

    private func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespaces)
    }

    private func create() {
        guard canCreate else { return }
        Task {
            guard let deck = await model.createDeck(named: trimmed(name), in: course, newCourseName: trimmed(courseName)) else { return }
            composer.deck = deck
            dismiss()
        }
    }
}
