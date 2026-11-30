import Foundation

/// Tables behind the Learning melody source. Both sync.
///
/// `learning_deck` holds one row per import: the whole deck as JSON and the time its file was
/// written. The row written last is the deck.
/// `learning_progress` holds one row per phrase that has been asked, named by the phrase's
/// stable id so it survives a new import. `waitingSince` is a reading of the question clock.
nonisolated enum LearningSchema {
    static let tables = [
        """
        CREATE TABLE learning_deck (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            deckJson TEXT NOT NULL,
            writtenAt REAL NOT NULL
        );
        """,
        """
        CREATE TABLE learning_progress (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            phraseId TEXT NOT NULL,
            chainEnd INTEGER NOT NULL DEFAULT 0,
            chunkEnd INTEGER NOT NULL DEFAULT 0,
            gap INTEGER NOT NULL DEFAULT 0,
            waitingSince INTEGER NOT NULL DEFAULT 0
        );
        """,
        "CREATE INDEX idx_learning_progress_phrase ON learning_progress(phraseId);"
    ]
}
