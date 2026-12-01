import SwiftUI

/// The Lessons tab: tonight's lesson on top, then what is coming and what has been.
struct LessonsView: View {
    @EnvironmentObject private var library: LessonLibrary
    @EnvironmentObject private var cards: CardsModel
    @EnvironmentObject private var keyboard: CoreMIDIAdapter
    @EnvironmentObject private var settingsStore: SettingsStore
    @Environment(\.horizontalSizeClass) private var sizeClass
    @StateObject private var totals = LessonPlayTotals.live()
    /// False for the first appearance only: a lesson a launch puts back comes up at once, with no slide over the list.
    @State private var hasAppeared = false

    private var isCompact: Bool { sizeClass == .compact }

    var body: some View {
        Group {
            if library.lessons.isEmpty {
                LessonsEmptyView().padding(.horizontal, isCompact ? 20 : 40).padding(.top, isCompact ? 20 : 44)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        LessonsHeader()
                        shelf(library.shelf)
                    }
                    .padding(.horizontal, isCompact ? 20 : 40)
                    .padding(.top, isCompact ? 20 : 44)
                    .padding(.bottom, 40)
                    .frame(maxWidth: 1024, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                .refreshable {
                    await library.refresh()
                    await totals.refresh()
                }
            }
        }
        .environmentObject(totals)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(.systemGroupedBackground))
        .task {
            await library.refresh()
            await totals.refresh()
        }
        .onChange(of: cards.session) { _, session in
            if session == .signedIn { Task { await library.refresh() } }
        }
        .fullScreenCover(item: $library.showing, onDismiss: { Task { await totals.refresh() } }) { lesson in
            if let bundle = library.store.bundle(lesson.id) {
                LessonPageView(lesson: bundle, store: library.store, keyboard: keyboard, settingsStore: settingsStore)
                    .id(lesson.id)
            } else {
                LessonUnreadableView()
            }
        }
        .transaction { if !hasAppeared { $0.disablesAnimations = true } }
        .onAppear { hasAppeared = true }
    }

    @ViewBuilder
    private func shelf(_ shelf: LessonShelf) -> some View {
        if let featured = shelf.featured {
            LessonHeroView(lesson: featured, isTonight: shelf.isTonight)
        }
        LessonRowsView(title: "Coming up", lessons: shelf.comingUp)
        LessonRowsView(title: "Earlier", lessons: shelf.earlier)
    }
}

struct LessonsTitle: View {
    var body: some View {
        Text("Lessons").font(.system(size: 34, weight: .bold))
    }
}

/// The title, with the time played across every lesson beside it.
struct LessonsHeader: View {
    @EnvironmentObject private var totals: LessonPlayTotals

    var body: some View {
        HStack(spacing: 16) {
            LessonsTitle()
            Spacer(minLength: 0)
            if totals.played > 0 {
                HStack(spacing: 10) {
                    Image(systemName: "music.note").font(.system(size: 17, weight: .bold)).foregroundStyle(LessonInk.blue)
                    Text("\(LessonTime.clock(totals.played)) played").font(LessonInk.rounded(18)).monospacedDigit()
                }
                .padding(.leading, 16)
                .padding(.trailing, 20)
                .frame(height: 48)
                .background(Color(.secondarySystemGroupedBackground), in: Capsule())
            }
        }
    }
}

/// The time played in a lesson, over the picture of its first page.
struct LessonPlayBadge: View {
    @EnvironmentObject private var totals: LessonPlayTotals
    let lessonId: String

    var body: some View {
        if let time = totals.byLesson[lessonId], time.played > 0 {
            HStack(spacing: 6) {
                Text(LessonTime.clock(time.played)).fontWeight(.bold)
                if time.playedNights > 1 {
                    Text("· \(time.playedNights) nights").fontWeight(.medium).opacity(0.85)
                }
            }
            .font(.system(size: 13, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(LessonInk.paper)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(LessonInk.badge, in: Capsule())
        }
    }
}

/// The lesson to play now, large, with its first page.
struct LessonHeroView: View {
    @EnvironmentObject private var library: LessonLibrary
    @Environment(\.horizontalSizeClass) private var sizeClass
    let lesson: LessonSummary
    let isTonight: Bool

    private var isCompact: Bool { sizeClass == .compact }

    var body: some View {
        Button { library.showing = lesson } label: {
            HStack(spacing: isCompact ? 16 : 28) {
                LessonThumbnail(lessonId: lesson.id, width: 232)
                    .frame(width: isCompact ? 116 : 232, height: isCompact ? 150 : 300)
                    .lessonPaper()
                    .overlay(alignment: .bottomLeading) { LessonPlayBadge(lessonId: lesson.id).padding(isCompact ? 6 : 10) }
                VStack(alignment: .leading, spacing: 10) {
                    Text((isTonight ? "Tonight · " : "") + LessonDates.short(lesson.date))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(LessonInk.softLabel)
                    Text(lesson.title).font(.system(size: isCompact ? 22 : 28, weight: .bold)).multilineTextAlignment(.leading)
                    Text(details).font(.system(size: isCompact ? 15 : 17)).foregroundStyle(LessonInk.softLabel).multilineTextAlignment(.leading)
                    Text("Open")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color(.systemBackground))
                        .padding(.horizontal, 28)
                        .frame(height: 48)
                        .background(Color(.label), in: Capsule())
                        .padding(.top, 8)
                }
                Spacer(minLength: 0)
            }
            .padding(20)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var details: String {
        let freePlay = library.store.bundle(lesson.id)?.timers.contains { $0.id == "free-play" } ?? false
        let pages = "\(lesson.pages) \(lesson.pages == 1 ? "page" : "pages")"
        return "\(lesson.minutes) minutes\(freePlay ? ", then free play" : "") · \(pages)"
    }
}

/// A titled grid of lessons, each with its first page, date and title.
struct LessonRowsView: View {
    @EnvironmentObject private var library: LessonLibrary
    @Environment(\.horizontalSizeClass) private var sizeClass
    let title: String
    let lessons: [LessonSummary]

    var body: some View {
        if !lessons.isEmpty {
            Text(title).font(.system(size: 22, weight: .bold)).padding(.top, 8)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: sizeClass == .compact ? 150 : 200), spacing: 24, alignment: .top)], spacing: 28) {
                ForEach(lessons) { lesson in
                    Button { library.showing = lesson } label: { cell(lesson) }.buttonStyle(.plain)
                }
            }
        }
    }

    private func cell(_ lesson: LessonSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            LessonThumbnail(lessonId: lesson.id, width: 218)
                .aspectRatio(218.0 / 282, contentMode: .fit)
                .lessonPaper()
                .overlay(alignment: .bottomLeading) { LessonPlayBadge(lessonId: lesson.id).padding(8) }
            Text(LessonDates.short(lesson.date)).font(.system(size: 13, weight: .semibold)).foregroundStyle(LessonInk.softLabel)
            Text(lesson.title).font(.system(size: 16, weight: .semibold)).multilineTextAlignment(.leading)
        }
    }
}

extension View {
    /// The edge of a page picture: clipped, with a hairline around it.
    func lessonPaper() -> some View {
        clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color(.separator), lineWidth: 1))
    }
}

/// Shown with no lessons on the device: where they come from, and the login if that is what is missing.
struct LessonsEmptyView: View {
    @EnvironmentObject private var library: LessonLibrary
    @EnvironmentObject private var cards: CardsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LessonsTitle()
            Text(message).font(.system(size: 17)).foregroundStyle(LessonInk.softLabel)
            if library.needsLogin, cards.session == .signedOut {
                CardsLoginView(model: cards)
            } else if library.isRefreshing {
                ProgressView()
            } else if library.couldNotRefresh {
                Button("Try Again") { Task { await library.refresh() } }
            }
            Spacer(minLength: 0)
        }
        .task { await cards.restoreSession() }
    }

    private var message: String {
        if library.needsLogin { return "Your lessons come from your Memory Flash account. Log in to get them." }
        if library.couldNotRefresh { return "Couldn't reach Memory Flash." }
        return library.isRefreshing ? "Getting your lessons…" : "No lessons yet."
    }
}

/// A lesson whose files this build of the app cannot read.
struct LessonUnreadableView: View {
    @EnvironmentObject private var library: LessonLibrary

    var body: some View {
        VStack(spacing: 16) {
            Text("This lesson needs a newer version of MIDI Trainer.").font(.system(size: 17, weight: .semibold))
            Button("Back to Lessons") { library.showing = nil }
        }
    }
}
