import SwiftUI

/// The box for asking Claude about the lesson, with a few things he might ask and the message he last sent.
struct LessonAskView: View {
    @ObservedObject var model: LessonPageModel
    @ObservedObject var chat: LessonChat
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(spacing: 12) {
            if let sent = chat.sent {
                bubble(sent)
            }
            if chat.failed {
                Text("Couldn't send that. Try again in a moment.")
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 16)
                    .frame(height: 36)
                    .lessonGlass(in: Capsule())
            }
            let questions = model.questionContext.suggestions
            ViewThatFits(in: .horizontal) {
                suggestions(questions)
                suggestions(Array(questions.prefix(2)))
                suggestions(Array(questions.prefix(1)))
            }
            field
        }
    }

    private func bubble(_ text: String) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(text).font(.system(size: 16))
            Text("Sent to Claude").font(.system(size: 11, weight: .semibold)).opacity(0.8)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(GelFill(shape: RoundedRectangle(cornerRadius: 20, style: .continuous)))
        .frame(maxWidth: 640, alignment: .trailing)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private func suggestions(_ questions: [String]) -> some View {
        HStack(spacing: 8) {
            ForEach(questions, id: \.self) { question in
                Button { chat.text = question } label: {
                    Text(question).font(.system(size: 15, weight: .medium)).lineLimit(1)
                        .padding(.horizontal, 16)
                        .frame(height: 42)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .lessonGlass(in: Capsule())
            }
        }
    }

    private var field: some View {
        HStack(spacing: 8) {
            TextField("Ask Claude about this lesson", text: $chat.text)
                .font(.system(size: 17))
                .focused($isTyping)
                .submitLabel(.send)
                .onSubmit(send)
                .frame(height: 44)
            Button(action: send) {
                GelDisc(symbol: "arrow.up", size: 44, symbolSize: 18)
            }
            .buttonStyle(.plain)
            .opacity(chat.canSend ? 1 : 0.5)
            .disabled(!chat.canSend)
            .accessibilityLabel("Send to Claude")
        }
        .padding(.leading, 22)
        .padding(.trailing, 6)
        .frame(height: 56)
        .lessonGlass(in: Capsule())
    }

    private func send() {
        let context = model.questionContext
        isTyping = false
        Task { await chat.send(about: context) }
    }
}
