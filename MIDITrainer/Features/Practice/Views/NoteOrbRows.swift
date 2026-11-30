import SwiftUI

/// Lays the note orbs out in one full-size row, as short melodies always have been. A longer
/// melody, such as a whole learning phrase, keeps that row where the screen is wide enough and
/// otherwise uses smaller orbs in as few even rows as fit.
struct NoteOrbRows<Orb: View>: View {
    struct Layout: Hashable {
        let perRow: Int
        let orbSize: CGFloat
        let spacing: CGFloat
    }

    private static var longestClassicRow: Int { 6 }
    private static var mostRows: Int { 8 }

    let count: Int
    @ViewBuilder let orb: (_ index: Int, _ size: CGFloat) -> Orb

    private var layouts: [Layout] {
        let classic = Layout(perRow: count, orbSize: NoteOrbView.standardSize, spacing: 16)
        guard count > Self.longestClassicRow else { return [classic] }
        var seen: Set<Int> = []
        let perRow = (1...Self.mostRows)
            .map { Int((Double(count) / Double($0)).rounded(.up)) }
            .filter { seen.insert($0).inserted }
        return [classic] + perRow.map { Layout(perRow: $0, orbSize: NoteOrbView.compactSize, spacing: 8) }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(layouts, id: \.self) { layout in
                rows(layout)
            }
        }
    }

    private func rows(_ layout: Layout) -> some View {
        VStack(spacing: layout.spacing) {
            ForEach(Array(stride(from: 0, to: count, by: layout.perRow)), id: \.self) { start in
                HStack(spacing: layout.spacing) {
                    ForEach(Array(start..<min(start + layout.perRow, count)), id: \.self) { index in
                        orb(index, layout.orbSize)
                    }
                }
            }
        }
    }
}
