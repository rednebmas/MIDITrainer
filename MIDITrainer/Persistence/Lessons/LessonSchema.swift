import Foundation

/// Tables behind the Lessons tab. They do not go through practice sync: results travel to Memory Flash by
/// themselves (`LessonResultsSync`), so the piano coach can read them there.
///
/// `lesson_result` holds one row per pass, per partial pass (bars on repeat, or a time through he left) and
/// per stretch of time, named by an id made up on the device that recorded it. A stretch still running is `isOpen` and is not uploaded until it ends.
/// `lesson_section_state` holds the tempo and click choice he last left each section on, on this device, and
/// how many beats he has covered there, the voicing he picked, and whether the keyboard plays its notes for him
/// to hear; `covered` is NULL until he changes the number the lesson starts on, and `voicing` until he picks one.
/// `lesson_place` holds where he left each lesson on this device: the page, how far down it he had scrolled,
/// and the bars he had on repeat, which are NULL when he had none.
/// `lesson_ink` holds what he wrote with the Pencil on each page, as PencilKit's drawing in base64, and travels to
/// his other device through Memory Flash by itself (`LessonInkSync`); `isUploaded` is 0 for a change Memory Flash
/// has not taken yet, and `lesson_sync.inkCursor` is how far down the account's ink this device has read.
nonisolated enum LessonSchema {
    static let ink = [
        """
        CREATE TABLE lesson_ink (
            lessonId TEXT NOT NULL,
            page INTEGER NOT NULL,
            drawing TEXT NOT NULL,
            changedAt REAL NOT NULL,
            device TEXT NOT NULL,
            isUploaded INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (lessonId, page)
        );
        """,
        "ALTER TABLE lesson_sync ADD COLUMN inkCursor TEXT NOT NULL DEFAULT '';"
    ]

    static let coveredBeats = ["ALTER TABLE lesson_section_state ADD COLUMN covered INTEGER;"]
    static let voicing = ["ALTER TABLE lesson_section_state ADD COLUMN voicing TEXT;"]
    static let playAlong = ["ALTER TABLE lesson_section_state ADD COLUMN playAlong INTEGER NOT NULL DEFAULT 0;"]
    static let timing = ["ALTER TABLE lesson_section_state ADD COLUMN timing INTEGER;"]

    static let place = [
        """
        CREATE TABLE lesson_place (
            lessonId TEXT PRIMARY KEY,
            page INTEGER NOT NULL,
            top REAL NOT NULL,
            sectionId TEXT,
            fromBar INTEGER,
            toBar INTEGER
        );
        """
    ]

    static let tables = [
        """
        CREATE TABLE lesson_result (
            id TEXT PRIMARY KEY,
            kind TEXT NOT NULL,
            lessonId TEXT NOT NULL,
            targetId TEXT NOT NULL,
            at REAL NOT NULL,
            device TEXT NOT NULL,
            body TEXT NOT NULL,
            isOpen INTEGER NOT NULL DEFAULT 0,
            isUploaded INTEGER NOT NULL DEFAULT 0
        );
        """,
        "CREATE INDEX idx_lesson_result_lesson ON lesson_result(lessonId);",
        """
        CREATE TABLE lesson_section_state (
            lessonId TEXT NOT NULL,
            sectionId TEXT NOT NULL,
            tempo INTEGER NOT NULL,
            clickOn INTEGER NOT NULL,
            PRIMARY KEY (lessonId, sectionId)
        );
        """,
        """
        CREATE TABLE lesson_sync (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            cursor TEXT NOT NULL DEFAULT ''
        );
        """,
        "INSERT INTO lesson_sync (id) VALUES (1);"
    ]
}
