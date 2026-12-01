import SwiftUI

/// Time on the lesson, from the time pill: played in all and in each section, then played and open each night.
struct LessonTimePanel: View {
    @ObservedObject var model: LessonPageModel
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { moment in
            content(model.book.playTime(at: moment.date), now: moment.date)
        }
        .foregroundStyle(LessonInk.ink)
        .padding(.horizontal, sizeClass == .compact ? 18 : 28)
        .padding(.top, 24)
        .padding(.bottom, sizeClass == .compact ? 20 : 28)
        .frame(maxWidth: 560)
        .lessonGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private func content(_ time: LessonPlayTime, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            LessonTimeTotal(time: time)
            LessonTimeTargets(lesson: model.lesson, time: time)
            if !time.nights.isEmpty {
                Rectangle().fill(LessonInk.hairline).frame(height: 1)
                Text("Per night").font(.system(size: 15, weight: .bold))
                LessonTimeNights(time: time, now: now)
            }
        }
    }

    private var header: some View {
        HStack {
            Text("Time on this lesson").font(.system(size: 20, weight: .bold))
            Spacer()
            Button { model.showsTime = false } label: {
                Text("Done").font(.system(size: 16, weight: .semibold)).padding(.horizontal, 18).frame(height: 44)
            }
            .buttonStyle(WellButtonStyle(isDark: true, radius: 22))
        }
    }
}

/// The time played in all, large, with the time the lesson has been open under it.
private struct LessonTimeTotal: View {
    let time: LessonPlayTime

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(LessonTime.clock(time.played)).font(LessonInk.rounded(56)).monospacedDigit()
                Text(nights).font(LessonInk.rounded(18, .semibold)).foregroundStyle(LessonInk.soft)
            }
            Text("\(LessonTime.minutes(time.open)) with the lesson open").font(.system(size: 14)).foregroundStyle(LessonInk.soft)
        }
    }

    private var nights: String {
        time.playedNights > 1 ? "played over \(time.playedNights) nights" : "played"
    }
}

/// A bar for each section, and one for free play, with the time played there.
private struct LessonTimeTargets: View {
    let lesson: LessonBundle
    let time: LessonPlayTime

    private var rows: [(id: String, name: String, seconds: Double, isFree: Bool)] {
        lesson.sections.map { ($0.id, $0.name, time.byTarget[$0.id] ?? 0, false) }
            + [(LessonPlayTime.freePlay, "Free play", time.byTarget[LessonPlayTime.freePlay] ?? 0, true)]
    }

    var body: some View {
        let most = max(rows.map(\.seconds).max() ?? 0, 1)
        VStack(spacing: 12) {
            ForEach(rows, id: \.id) { row in
                HStack(spacing: 14) {
                    Text(row.name).font(.system(size: 15, weight: .semibold)).lineLimit(1).frame(width: 170, alignment: .leading)
                    LessonTimeBar(share: row.seconds / most, color: row.isFree ? LessonInk.green : LessonInk.blue)
                    Text(LessonTime.clock(row.seconds)).font(LessonInk.rounded(15, .semibold)).monospacedDigit()
                        .frame(minWidth: 56, alignment: .trailing)
                }
            }
        }
    }
}

private struct LessonTimeBar: View {
    let share: Double
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(LessonInk.well)
                .overlay(alignment: .leading) { Capsule().fill(color).frame(width: proxy.size.width * min(max(share, 0), 1)) }
        }
        .frame(height: 10)
    }
}

/// A bar for each night he spent time on the lesson: its height the time played, with the time open under the date.
private struct LessonTimeNights: View {
    let time: LessonPlayTime
    let now: Date
    private static let barHeight = 90.0

    var body: some View {
        let most = max(time.nights.map(\.played).max() ?? 0, 1)
        let tonight = LessonPlayTime.night(of: now)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .bottom, spacing: 28) {
                ForEach(time.nights) { night in
                    column(night, height: max(Self.barHeight * night.played / most, 2), isTonight: night.day == tonight)
                }
            }
            .padding(.horizontal, 4)
        }
        .defaultScrollAnchor(.leading, for: .alignment)
        .defaultScrollAnchor(.trailing, for: .initialOffset)
    }

    private func column(_ night: LessonPlayTime.Night, height: Double, isTonight: Bool) -> some View {
        VStack(spacing: 6) {
            UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8)
                .fill(isTonight ? LessonInk.deepBlue : LessonInk.blue)
                .frame(width: 44, height: height)
            Text(LessonTime.clock(night.played)).font(LessonInk.rounded(16)).monospacedDigit().padding(.top, 2)
            VStack(spacing: 1) {
                Text(isTonight ? "Tonight" : LessonDates.short(night.day))
                    .font(.system(size: 12, weight: .semibold))
                Text("\(LessonTime.minutes(night.open)) open").font(.system(size: 12))
            }
            .foregroundStyle(LessonInk.soft)
        }
        .frame(width: 96)
    }
}

/// How much of the lesson's minutes he has played tonight, as a ring.
struct LessonPlayRing: View {
    let share: Double

    var body: some View {
        ZStack {
            Circle().stroke(LessonInk.well, lineWidth: 3.5)
            Circle().trim(from: 0, to: min(max(share, 0), 1))
                .stroke(LessonInk.blue, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 18, height: 18)
    }
}
