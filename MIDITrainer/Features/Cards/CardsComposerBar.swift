import PhotosUI
import SwiftUI

struct CardsComposerBar: View {
    @ObservedObject var composer: CardsComposer
    @State private var pickedPhoto: PhotosPickerItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let photo = composer.photo { attachment(photo) }
            HStack(alignment: .bottom, spacing: 12) {
                PhotosPicker(selection: $pickedPhoto, matching: .images) {
                    Label("Add Photo", systemImage: "photo")
                }
                CardsDraftOptionsMenu(options: $composer.options)
                TextField("Chords, or what to make", text: $composer.text, axis: .vertical)
                    .lineLimit(1...6)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
                Button("Send", systemImage: "arrow.up.circle.fill", action: composer.send)
                    .font(.title)
                    .disabled(!composer.canSend)
            }
            .labelStyle(.iconOnly)
            .font(.title3)
        }
        .task(id: pickedPhoto) { await loadPickedPhoto() }
    }

    private func attachment(_ photo: UIImage) -> some View {
        Image(uiImage: photo)
            .resizable()
            .scaledToFill()
            .frame(width: 64, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(alignment: .topTrailing) {
                Button("Remove Photo", systemImage: "xmark.circle.fill") {
                    composer.photo = nil
                    pickedPhoto = nil
                }
                .labelStyle(.iconOnly)
                .foregroundStyle(.white, .black.opacity(0.7))
                .offset(x: 8, y: -8)
            }
    }

    private func loadPickedPhoto() async {
        guard let data = try? await pickedPhoto?.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else { return }
        composer.photo = image
        pickedPhoto = nil
    }
}

struct CardsDraftOptionsMenu: View {
    @Binding var options: CardsDraftOptions

    var body: some View {
        Menu {
            Section("Make") {
                ForEach(CardsCardType.allCases) { type in
                    Toggle(type.title, isOn: Binding(
                        get: { options.cardTypes.contains(type) },
                        set: { _ in options.toggle(type) }
                    ))
                }
            }
            Section {
                Toggle("Split long sections", isOn: $options.splitLongSections)
                Toggle("Also as roman numerals", isOn: $options.romanVariants)
            }
        } label: {
            Label("Card Options", systemImage: "slider.horizontal.3")
        }
        .menuActionDismissBehavior(.disabled)
    }
}
