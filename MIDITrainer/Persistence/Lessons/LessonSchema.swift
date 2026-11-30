import Foundation

/// Tables behind the Lessons tab. They do not go through practice sync: results travel to Memory Flash by
/// themselves (`LessonResultsSync`), so the piano coach can read them there.
///
/// `lesson_result` holds one row per pass and per stretch of time, named by an id made up on the device that
/// recorded it. A stretch still running is `isOpen` and is not uploaded until it ends.
/// `lesson_section_state` holds the tempo and click choice he last left each section on, on this device.
nonisolated enum LessonSchema {
    static let migration = Migration(version: 20, statements: [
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
    ])
}
