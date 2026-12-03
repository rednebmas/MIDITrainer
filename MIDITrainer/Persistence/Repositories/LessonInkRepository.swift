import Foundation

/// What he has written with the Pencil on his lessons, page by page, and which of it Memory Flash has yet to take.
nonisolated final class LessonInkRepository {
    private static let columns = "lessonId, page, drawing, changedAt, device"

    private let db: Database

    init(db: Database) {
        self.db = db
    }

    static func live() -> LessonInkRepository {
        do {
            return LessonInkRepository(db: try Database())
        } catch {
            fatalError("Failed to open database: \(error)")
        }
    }

    func pages(ofLesson lessonId: String) throws -> [LessonInkPage] {
        try db.readWrite { handle in
            try SQLStatement("SELECT \(Self.columns) FROM lesson_ink WHERE lessonId = ?1 ORDER BY page;", handle)
                .rows([.text(lessonId)]).compactMap(Self.page)
        }
    }

    /// A change made on this device, to be sent on.
    func save(_ page: LessonInkPage) throws {
        try db.readWrite { handle in
            try SQLStatement("""
            INSERT OR REPLACE INTO lesson_ink (\(Self.columns), isUploaded) VALUES (?1, ?2, ?3, ?4, ?5, 0);
            """, handle).run(Self.values(of: page))
        }
    }

    func waitingForUpload() throws -> [LessonInkPage] {
        try db.readWrite { handle in
            try SQLStatement("SELECT \(Self.columns) FROM lesson_ink WHERE isUploaded = 0 ORDER BY changedAt;", handle)
                .rows().compactMap(Self.page)
        }
    }

    /// Memory Flash has the page as it was when sent. A change made since is still waiting.
    func markUploaded(_ page: LessonInkPage) throws {
        try db.readWrite { handle in
            try SQLStatement("""
            UPDATE lesson_ink SET isUploaded = 1 WHERE lessonId = ?1 AND page = ?2 AND changedAt = ?3;
            """, handle).run([.text(page.lessonId), .integer(Int64(page.page)), .real(page.changedAt.timeIntervalSince1970)])
        }
    }

    /// Takes in pages as Memory Flash has them. The newest change of a page wins, so one older than the copy
    /// here, sent or not, is passed over. Returns the pages that changed here.
    func merge(_ pages: [LessonInkPage], cursor: String) throws -> [LessonInkPage] {
        try db.transaction { handle in
            let current = try SQLStatement("SELECT changedAt FROM lesson_ink WHERE lessonId = ?1 AND page = ?2;", handle)
            let replace = try SQLStatement("""
            INSERT OR REPLACE INTO lesson_ink (\(Self.columns), isUploaded) VALUES (?1, ?2, ?3, ?4, ?5, 1);
            """, handle)
            var taken: [LessonInkPage] = []
            for page in pages {
                let here = try current.rows([.text(page.lessonId), .integer(Int64(page.page))]).first?[0].double
                if let here, here >= page.changedAt.timeIntervalSince1970 { continue }
                try replace.run(Self.values(of: page))
                taken.append(page)
            }
            try SQLStatement("UPDATE lesson_sync SET inkCursor = ?1;", handle).run([.text(cursor)])
            return taken
        }
    }

    func cursor() throws -> String {
        try db.readWrite { try SQLStatement("SELECT inkCursor FROM lesson_sync;", $0).rows().first?[0].text ?? "" }
    }

    private static func values(of page: LessonInkPage) -> [RowValue] {
        [
            .text(page.lessonId), .integer(Int64(page.page)), .text(page.drawing.base64EncodedString()),
            .real(page.changedAt.timeIntervalSince1970), .text(page.device)
        ]
    }

    private static func page(_ row: [RowValue]) -> LessonInkPage? {
        guard let lessonId = row[0].text, let page = row[1].integer, let drawing = row[2].text.flatMap({ Data(base64Encoded: $0) }),
              let changedAt = row[3].double, let device = row[4].text else { return nil }
        return LessonInkPage(
            lessonId: lessonId, page: Int(page), drawing: drawing, changedAt: Date(timeIntervalSince1970: changedAt), device: device
        )
    }
}
