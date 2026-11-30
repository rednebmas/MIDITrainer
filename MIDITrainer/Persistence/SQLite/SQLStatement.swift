import Foundation
import SQLite3

/// A prepared statement that can be run repeatedly with different values.
nonisolated final class SQLStatement {
    private let statement: OpaquePointer
    private let sql: String

    init(_ sql: String, _ handle: OpaquePointer) throws {
        var prepared: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &prepared, nil) == SQLITE_OK, let prepared else {
            throw DatabaseError.statementFailed(message: "\(String(cString: sqlite3_errmsg(handle))): \(sql)")
        }
        statement = prepared
        self.sql = sql
    }

    deinit {
        sqlite3_finalize(statement)
    }

    func run(_ values: [RowValue] = []) throws {
        _ = try rows(values)
    }

    func rows(_ values: [RowValue] = []) throws -> [[RowValue]] {
        defer { sqlite3_reset(statement) }
        bind(values)
        var rows: [[RowValue]] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: rows.append(currentRow())
            case SQLITE_DONE: return rows
            default: throw DatabaseError.statementFailed(message: "Failed to run: \(sql)")
            }
        }
    }

    private func bind(_ values: [RowValue]) {
        for (offset, value) in values.enumerated() {
            let index = Int32(offset + 1)
            switch value {
            case .null: sqlite3_bind_null(statement, index)
            case .integer(let value): sqlite3_bind_int64(statement, index, value)
            case .real(let value): sqlite3_bind_double(statement, index, value)
            case .text(let value): sqlite3_bind_text(statement, index, value, -1, SQLITE_TRANSIENT)
            }
        }
    }

    private func currentRow() -> [RowValue] {
        (0..<sqlite3_column_count(statement)).map { column in
            switch sqlite3_column_type(statement, column) {
            case SQLITE_INTEGER: .integer(sqlite3_column_int64(statement, column))
            case SQLITE_FLOAT: .real(sqlite3_column_double(statement, column))
            case SQLITE_TEXT: .text(String(cString: sqlite3_column_text(statement, column)))
            default: .null
            }
        }
    }
}
