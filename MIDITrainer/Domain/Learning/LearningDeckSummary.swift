import Foundation

/// The line under the Learning source in Settings: what is in the deck and how it is asked.
nonisolated struct LearningDeckSummary {
    let library: LearningLibrary
    let maxLength: Int

    var text: String {
        let songs = library.deck.songs.count
        guard songs > 0 else {
            return "No songs in the learning deck yet. Until one is imported, Learning plays random melodies."
        }
        let phrases = library.entries.count
        return "\(phrases) phrase\(phrases == 1 ? "" : "s") from \(songs) song\(songs == 1 ? "" : "s") you're learning. "
            + "Each starts as excerpts of up to \(maxLength) notes and grows to the whole phrase as you pass them. "
            + "Learning has its own queue and schedule, so Question Mode doesn't apply."
    }
}
