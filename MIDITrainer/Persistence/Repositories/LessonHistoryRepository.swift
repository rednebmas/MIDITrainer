import Foundation

/// What he has done in his lessons: every pass and stretch of time, how he left each section set, and where
/// he left each lesson.
nonisolated final class LessonHistoryRepository {
    struct SectionState: Equatable, Sendable {
        var tempo: Int
        var clickOn: Bool
        /// How many beats he has covered there, once he has changed the number the lesson starts on.
        var covered: Int? = nil
        /// The voicing he picked there, once he has picked one.
        var voicing: String? = nil
        /// Whether the keyboard plays its notes for him to hear.
        var playAlong = false
        /// Whether his timing is drawn under its notes, once he has switched it himself.
        var timing: Bool? = nil
    }

    private static let columns = "id, kind, lessonId, targetId, at, device, body"

    private let db: Database

    init(db: Database) {
        self.db = db
    }

    static func live() -> LessonHistoryRepository {
        do {
            return LessonHistoryRepository(db: try Database())
        } catch {
            fatalError("Failed to open database: \(error)")
        }
    }

    /// Stores a result made on this device. Saving an open stretch again replaces its length so far.
    func save(_ result: LessonResult, isOpen: Bool = false) throws {
        try db.readWrite { handle in
            try SQLStatement("""
            INSERT INTO lesson_result (\(Self.columns), isOpen) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)
            ON CONFLICT(id) DO UPDATE SET body = excluded.body, isOpen = excluded.isOpen WHERE isUploaded = 0;
            """, handle).run(Self.values(of: result) + [.integer(isOpen ? 1 : 0)])
        }
    }

    /// Stretches left open by an app that was closed while one was running end where they last got to.
    func closeOpenStretches() throws {
        try db.readWrite { try Database.execute(statement: "UPDATE lesson_result SET isOpen = 0 WHERE isOpen = 1;", db: $0) }
    }

    func results(forLesson lessonId: String) throws -> [LessonResult] {
        try db.readWrite { handle in
            try SQLStatement("SELECT \(Self.columns) FROM lesson_result WHERE lessonId = ?1 ORDER BY at, id;", handle)
                .rows([.text(lessonId)]).compactMap(Self.result)
        }
    }

    /// Every stretch of time in every lesson, for the time played on the Lessons tab.
    func stretches() throws -> [LessonResult] {
        try db.readWrite { handle in
            try SQLStatement("SELECT \(Self.columns) FROM lesson_result WHERE kind = 'time' ORDER BY at, id;", handle)
                .rows().compactMap(Self.result)
        }
    }

    func waitingForUpload(limit: Int) throws -> [LessonResult] {
        try db.readWrite { handle in
            let sql = "SELECT \(Self.columns) FROM lesson_result WHERE isUploaded = 0 AND isOpen = 0 ORDER BY at, id LIMIT ?1;"
            return try SQLStatement(sql, handle).rows([.integer(Int64(limit))]).compactMap(Self.result)
        }
    }

    func markUploaded(_ ids: [String]) throws {
        try db.transaction { handle in
            let mark = try SQLStatement("UPDATE lesson_result SET isUploaded = 1 WHERE id = ?1;", handle)
            for id in ids { try mark.run([.text(id)]) }
        }
    }

    /// Takes in results another device uploaded, and remembers how far down the account's list this device has read.
    func merge(_ results: [LessonResult], cursor: String) throws {
        try db.transaction { handle in
            let insert = try SQLStatement("""
            INSERT INTO lesson_result (\(Self.columns), isUploaded) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, 1)
            ON CONFLICT(id) DO NOTHING;
            """, handle)
            for result in results { try insert.run(Self.values(of: result)) }
            try SQLStatement("UPDATE lesson_sync SET cursor = ?1;", handle).run([.text(cursor)])
        }
    }

    func cursor() throws -> String {
        try db.readWrite { try SQLStatement("SELECT cursor FROM lesson_sync;", $0).rows().first?[0].text ?? "" }
    }

    func state(lessonId: String, sectionId: String) throws -> SectionState? {
        try db.readWrite { handle in
            let sql = "SELECT tempo, clickOn, covered, voicing, playAlong, timing FROM lesson_section_state WHERE lessonId = ?1 AND sectionId = ?2;"
            guard let row = try SQLStatement(sql, handle).rows([.text(lessonId), .text(sectionId)]).first,
                  let tempo = row[0].integer, let clickOn = row[1].integer else { return nil }
            return SectionState(
                tempo: Int(tempo), clickOn: clickOn != 0, covered: row[2].integer.map(Int.init), voicing: row[3].text,
                playAlong: row[4].integer == 1, timing: row[5].integer.map { $0 != 0 }
            )
        }
    }

    func setState(_ state: SectionState, lessonId: String, sectionId: String) throws {
        try db.readWrite { handle in
            try SQLStatement("""
            INSERT INTO lesson_section_state (lessonId, sectionId, tempo, clickOn, covered, voicing, playAlong, timing)
            VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)
            ON CONFLICT(lessonId, sectionId) DO UPDATE
            SET tempo = excluded.tempo, clickOn = excluded.clickOn, covered = excluded.covered, voicing = excluded.voicing,
                playAlong = excluded.playAlong, timing = excluded.timing;
            """, handle).run([
                .text(lessonId), .text(sectionId), .integer(Int64(state.tempo)), .integer(state.clickOn ? 1 : 0),
                state.covered.map { .integer(Int64($0)) } ?? .null, state.voicing.map { .text($0) } ?? .null,
                .integer(state.playAlong ? 1 : 0), state.timing.map { .integer($0 ? 1 : 0) } ?? .null
            ])
        }
    }

    func place(lessonId: String) throws -> LessonPlace? {
        try db.readWrite { handle in
            let sql = "SELECT page, top, sectionId, fromBar, toBar FROM lesson_place WHERE lessonId = ?1;"
            guard let row = try SQLStatement(sql, handle).rows([.text(lessonId)]).first,
                  let page = row[0].integer, let top = row[1].double else { return nil }
            var place = LessonPlace(page: Int(page), top: top)
            if let sectionId = row[2].text, let from = row[3].integer, let to = row[4].integer {
                place.bars = BarSelection(sectionId: sectionId, from: Int(from), to: Int(to))
            }
            return place
        }
    }

    func setPlace(_ place: LessonPlace, lessonId: String) throws {
        let bar = { (number: Int?) in number.map { RowValue.integer(Int64($0)) } ?? .null }
        try db.readWrite { handle in
            let sql = "INSERT OR REPLACE INTO lesson_place (lessonId, page, top, sectionId, fromBar, toBar) VALUES (?1, ?2, ?3, ?4, ?5, ?6);"
            try SQLStatement(sql, handle).run([
                .text(lessonId), .integer(Int64(place.page)), .real(place.top),
                place.bars.map { .text($0.sectionId) } ?? .null, bar(place.bars?.from), bar(place.bars?.to)
            ])
        }
    }

    private static func values(of result: LessonResult) -> [RowValue] {
        [
            .text(result.id), .text(result.kind.rawValue), .text(result.lessonId), .text(result.targetId),
            .real(result.at.timeIntervalSince1970), .text(result.device), .text(result.body)
        ]
    }

    private static func result(_ row: [RowValue]) -> LessonResult? {
        guard let id = row[0].text, let kind = row[1].text.flatMap(LessonResult.Kind.init(rawValue:)),
              let lessonId = row[2].text, let targetId = row[3].text, let at = row[4].double,
              let device = row[5].text, let body = row[6].text else { return nil }
        return LessonResult(
            id: id, kind: kind, lessonId: lessonId, targetId: targetId,
            at: Date(timeIntervalSince1970: at), device: device, body: body
        )
    }
}
