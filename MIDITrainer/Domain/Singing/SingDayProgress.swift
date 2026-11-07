import Foundation

nonisolated struct SingDayProgress: Identifiable, Equatable {
    let day: Date
    let averageMissCents: Double
    let averageWobbleCents: Double?
    let noteCount: Int

    var id: Date { day }
}
