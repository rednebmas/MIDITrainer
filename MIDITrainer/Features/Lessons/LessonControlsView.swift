import SwiftUI

/// The floating controls a tap in the middle of the page brings up: back to Lessons, the title and page, time
/// played tonight (which opens the time on the lesson) and the metronome on top; the pages and the box for asking Claude below.
struct LessonControlsView: View {
    @ObservedObject var model: LessonPageModel
    let close: () -> Void
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                backPill.fixedSize()
                Spacer(minLength: 0)
                titlePill
                Spacer(minLength: 0)
                timePill.fixedSize()
            }
            Spacer(minLength: 0)
            #if DEBUG
            GazePill(gaze: model.gaze)
            #endif
            PageStripView(model: model)
            if let chat = model.chat {
                LessonAskView(model: model, chat: chat)
            }
        }
        .foregroundStyle(LessonInk.ink)
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 20)
    }

    private var backPill: some View {
        Button(action: close) {
            HStack(spacing: 6) {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .bold))
                if sizeClass != .compact {
                    Text("Lessons").font(.system(size: 17, weight: .semibold))
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, sizeClass == .compact ? 14 : 18)
            .frame(height: 48)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .lessonGlass(in: Capsule())
        .accessibilityLabel("Lessons")
    }

    private var titlePill: some View {
        VStack(spacing: 0) {
            Text(model.lesson.title).font(.system(size: 15, weight: .bold)).lineLimit(1)
            Text("\(LessonDates.short(model.lesson.date)) · page \(model.page) of \(model.lesson.pages.count)")
                .font(.system(size: 12))
                .foregroundStyle(LessonInk.soft)
                .lineLimit(1)
        }
        .padding(.horizontal, sizeClass == .compact ? 14 : 22)
        .frame(height: 48)
        .lessonGlass(in: Capsule())
    }

    private var timePill: some View {
        HStack(spacing: 10) {
            Button(action: model.openTime) {
                TimelineView(.periodic(from: .now, by: 1)) { moment in
                    tonight(model.book.playTime(at: moment.date).played(onNightOf: moment.date))
                }
            }
            .buttonStyle(.plain)
            Button(action: model.openMetronome) {
                Image(systemName: "metronome").font(.system(size: 17, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .background(LessonInk.well, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Metronome")
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .frame(height: 48)
        .lessonGlass(in: Capsule())
    }

    private func tonight(_ played: Double) -> some View {
        let planned = Double(model.lesson.minutes * 60)
        return HStack(spacing: 8) {
            LessonPlayRing(share: played / planned)
            Text("\(LessonTime.clock(played)) of \(LessonTime.clock(planned))")
                .font(LessonInk.rounded(15, .semibold))
                .monospacedDigit()
                .fixedSize()
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Played tonight: \(LessonTime.clock(played)) of \(model.lesson.minutes) minutes. Time on this lesson")
    }
}

/// Small pictures of the pages, to jump to one.
struct PageStripView: View {
    @ObservedObject var model: LessonPageModel
    @EnvironmentObject private var library: LessonLibrary

    var body: some View {
        if model.lesson.pages.count > 1 {
            HStack(spacing: 10) {
                ForEach(1...model.lesson.pages.count, id: \.self) { number in
                    Button { model.page = number } label: { thumbnail(number) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Go to page \(number)")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .lessonGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private func thumbnail(_ number: Int) -> some View {
        let isCurrent = number == model.page
        return VStack(spacing: 0) {
            LessonThumbnail(lessonId: model.lesson.id, page: number, width: 104)
                .frame(width: 52, height: 66)
                .clipped()
            Text("\(number)").font(.system(size: 10, weight: .semibold)).foregroundStyle(LessonInk.soft)
        }
        .frame(width: 58, height: 80)
        .background(LessonInk.paper)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isCurrent ? LessonInk.deepBlue : LessonInk.hairline, lineWidth: isCurrent ? 2.5 : 1)
        )
    }
}
