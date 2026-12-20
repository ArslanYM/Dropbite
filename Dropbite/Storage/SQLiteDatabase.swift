import Foundation
import SQLite3

/// A value bound to, or read from, a SQLite statement.
enum SQLiteValue: Equatable, Sendable {
    case null
    case integer(Int64)
    case real(Double)
    case text(String)
    case blob(Data)

    static func optionalText(_ value: String?) -> SQLiteValue {
        value.map { .text($0) } ?? .null
    }

    static func bool(_ value: Bool) -> SQLiteValue {
        .integer(value ? 1 : 0)
    }

    static func date(_ value: Date) -> SQLiteValue {
        .real(value.timeIntervalSince1970)
    }
}

struct SQLiteError: Error, CustomStringConvertible {
    let code: Int32
    let message: String

    var description: String { "SQLite error \(code): \(message)" }
}

/// One result row, addressed by column index.
struct SQLiteRow {
    let values: [SQLiteValue]

    func int(_ index: Int) -> Int64 {
        switch values[index] {
        case .integer(let value): return value
        case .real(let value): return Int64(value)
        default: return 0
        }
    }

    func double(_ index: Int) -> Double {
        switch values[index] {
        case .real(let value): return value
        case .integer(let value): return Double(value)
        default: return 0
        }
    }

    func bool(_ index: Int) -> Bool { int(index) != 0 }

    func string(_ index: Int) -> String? {
        if case .text(let value) = values[index] { return value }
        return nil
    }
}

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// A minimal wrapper around the SQLite C API. Not thread-safe by itself:
/// `ItemStore` is an actor and owns the only connection.
final class SQLiteDatabase {
    private var handle: OpaquePointer?

    /// Opens (and creates if needed) the database at `path`. Use `":memory:"` for tests.
    init(path: String) throws {
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let code = sqlite3_open_v2(path, &handle, flags, nil)
        guard code == SQLITE_OK else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unable to open database"
            sqlite3_close_v2(handle)
            handle = nil
            throw SQLiteError(code: code, message: message)
        }
        sqlite3_busy_timeout(handle, 3_000)
        try executeScript("PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL;")
    }

    deinit {
        sqlite3_close_v2(handle)
    }

    var lastInsertRowID: Int64 { sqlite3_last_insert_rowid(handle) }

    var changes: Int { Int(sqlite3_changes(handle)) }

    /// Runs one or more statements that take no parameters.
    func executeScript(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw lastError() }
    }

    /// Runs a single statement and discards its rows.
    func execute(_ sql: String, _ parameters: [SQLiteValue] = []) throws {
        _ = try query(sql, parameters)
    }

    /// Runs a single statement and returns all rows.
    func query(_ sql: String, _ parameters: [SQLiteValue] = []) throws -> [SQLiteRow] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else { throw lastError() }
        defer { sqlite3_finalize(statement) }

        for (offset, parameter) in parameters.enumerated() {
            let index = Int32(offset + 1)
            let code: Int32
            switch parameter {
            case .null:
                code = sqlite3_bind_null(statement, index)
            case .integer(let value):
                code = sqlite3_bind_int64(statement, index, value)
            case .real(let value):
                code = sqlite3_bind_double(statement, index, value)
            case .text(let value):
                code = sqlite3_bind_text(statement, index, value, -1, sqliteTransient)
            case .blob(let value):
                code = value.withUnsafeBytes { buffer in
                    sqlite3_bind_blob(statement, index, buffer.baseAddress, Int32(buffer.count), sqliteTransient)
                }
            }
            guard code == SQLITE_OK else { throw lastError() }
        }

        var rows: [SQLiteRow] = []
        let columnCount = sqlite3_column_count(statement)
        while true {
            let code = sqlite3_step(statement)
            if code == SQLITE_DONE { break }
            guard code == SQLITE_ROW else { throw lastError() }
            var values: [SQLiteValue] = []
            values.reserveCapacity(Int(columnCount))
            for column in 0..<columnCount {
                switch sqlite3_column_type(statement, column) {
                case SQLITE_INTEGER:
                    values.append(.integer(sqlite3_column_int64(statement, column)))
                case SQLITE_FLOAT:
                    values.append(.real(sqlite3_column_double(statement, column)))
                case SQLITE_TEXT:
                    values.append(.text(String(cString: sqlite3_column_text(statement, column))))
                case SQLITE_BLOB:
                    let count = Int(sqlite3_column_bytes(statement, column))
                    if let bytes = sqlite3_column_blob(statement, column), count > 0 {
                        values.append(.blob(Data(bytes: bytes, count: count)))
                    } else {
                        values.append(.blob(Data()))
                    }
                default:
                    values.append(.null)
                }
            }
            rows.append(SQLiteRow(values: values))
        }
        return rows
    }

    /// Runs `body` inside a transaction and rolls back if it throws.
    func transaction<T>(_ body: () throws -> T) throws -> T {
        try executeScript("BEGIN IMMEDIATE")
        do {
            let result = try body()
            try executeScript("COMMIT")
            return result
        } catch {
            try? executeScript("ROLLBACK")
            throw error
        }
    }

    private func lastError() -> SQLiteError {
        SQLiteError(code: sqlite3_errcode(handle), message: String(cString: sqlite3_errmsg(handle)))
    }
}
