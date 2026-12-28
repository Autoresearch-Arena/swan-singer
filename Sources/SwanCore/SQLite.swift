// Author: Claude Opus 5.6 Low, on behalf of Mark Barney
// Date: 27-December-2026
// PURPOSE: The one way this app talks to a database file: the Mac's own SQLite with prepared statements, values that are
//          bound and never pasted into the question, everything-or-nothing changes, and errors that say what went wrong.
//          A file that is only read is also opened when its side files are gone. One connection to one file. It is not safe to use from two tasks at once by itself: whoever keeps one open
//          has to lock it, as WorkbenchStore does.
// SRP/DRY check: Pass - knows nothing about what is in a file. ArenaStore asks the results through it and cannot change
//          them; WorkbenchStore keeps the workbench with it.
import Foundation
import SQLite3

public final class Database {
    /// What can stand in a column.
    public enum Value: Sendable, Equatable {
        case text(String), whole(Int), number(Double), nothing
        /// Nothing when there is no text, or no number.
        public static func orNothing(_ text: String?) -> Value { text.map(Value.text) ?? .nothing }
        public static func orNothing(_ number: Double?) -> Value { number.map(Value.number) ?? .nothing }
    }

    /// One row of an answer, only while it is being read. Columns count from 0.
    public struct Row {
        fileprivate let statement: OpaquePointer
        /// Empty when there is nothing.
        public func text(_ column: Int) -> String {
            // By its length, so that a text with a zero character in it comes back whole.
            guard let start = sqlite3_column_text(statement, Int32(column)) else { return "" }
            return String(decoding: UnsafeBufferPointer(start: start, count: Int(sqlite3_column_bytes(statement, Int32(column)))), as: UTF8.self)
        }
        /// The bytes as they are, such as something packed. Empty when there is nothing.
        public func data(_ column: Int) -> Data {
            sqlite3_column_blob(statement, Int32(column)).map { Data(bytes: $0, count: Int(sqlite3_column_bytes(statement, Int32(column)))) } ?? Data()
        }
        public func flag(_ column: Int) -> Bool { sqlite3_column_int(statement, Int32(column)) != 0 }
        public func whole(_ column: Int) -> Int { Int(sqlite3_column_int64(statement, Int32(column))) }
        public func number(_ column: Int) -> Double { sqlite3_column_double(statement, Int32(column)) }
        public func isNothing(_ column: Int) -> Bool { sqlite3_column_type(statement, Int32(column)) == SQLITE_NULL }
        /// The whole row as it stands there, for copying it to another file.
        public var values: [Value] {
            (0..<Int(sqlite3_column_count(statement))).map { column in
                switch sqlite3_column_type(statement, Int32(column)) {
                case SQLITE_NULL: .nothing
                case SQLITE_INTEGER: .whole(whole(column))
                case SQLITE_FLOAT: .number(number(column))
                default: .text(text(column))
                }
            }
        }
    }

    public struct Failure: LocalizedError {
        /// SQLite's own number for what went wrong.
        public let code: Int32
        public let message: String
        public var errorDescription: String? { message }
        /// The file is damaged or is no database at all. A file that is only locked, or may not be opened, is not this.
        public var isUnreadable: Bool { code == SQLITE_NOTADB || code == SQLITE_CORRUPT }
    }

    private let handle: OpaquePointer
    /// How every error begins, such as "Results could not be read".
    private let trouble: String
    /// Statements stay prepared, which is what makes ten thousand rows quick.
    private var statements: [String: OpaquePointer] = [:]

    /// The file was read as one that nobody writes to. See `init`.
    public let isAtRest: Bool

    /// Opens a file where it is, never a copy: whoever else writes to it may keep the newest rows in a side file.
    /// To read only, the file has to be there and cannot be changed through this. Otherwise it is made when missing.
    ///
    /// A file in SQLite's write-ahead mode has its two side files only while somebody has it open. When the last one closes it,
    /// everything is in the file itself and the side files go. SQLite cannot open it to read only then, because it would have to
    /// make them again. So such a file is read as it stands, with nothing made beside it.
    public init(_ file: URL, readOnly: Bool, trouble: String) throws {
        let file = file.resolvingSymlinksInPath()   // the side files stand beside the file itself, and not beside a link to it
        var handle = try Self.open(file.path, readOnly ? SQLITE_OPEN_READONLY : SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, trouble), isAtRest = false
        // The file is only looked at with the first question. Rows waiting in a side file must not be passed over in silence.
        if readOnly, sqlite3_exec(handle, "SELECT 1 FROM sqlite_master LIMIT 1", nil, nil, nil) == SQLITE_CANTOPEN, Self.size(file.path + "-wal") == 0 {
            sqlite3_close(handle)
            handle = try Self.open(file.absoluteString + "?immutable=1", SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, trouble)
            isAtRest = true
        }
        (self.handle, self.trouble, self.isAtRest) = (handle, trouble, isAtRest)
    }

    private static func open(_ name: String, _ flags: Int32, _ trouble: String) throws -> OpaquePointer {
        var handle: OpaquePointer?
        guard sqlite3_open_v2(name, &handle, flags, nil) == SQLITE_OK, let handle else {
            let failure = failure(handle, trouble)
            sqlite3_close(handle)
            throw failure
        }
        sqlite3_busy_timeout(handle, 3000)   // somebody else may be writing right now
        return handle
    }

    /// Opens a file only to read it, for as long as `work` takes. When somebody began to write to a file at rest in the meantime, the
    /// answer can be half old and half new, so it is asked for again.
    public static func look<T>(in file: URL, trouble: String, _ work: (Database) throws -> T) throws -> T {
        let file = file.resolvingSymlinksInPath()
        for _ in 0..<3 {
            let before = changed(file.path), db = try Database(file, readOnly: true, trouble: trouble), answer = Result { try work(db) }
            if !db.isAtRest || changed(file.path) == before { return try answer.get() }
        }
        throw Failure(code: SQLITE_BUSY, message: "\(trouble): somebody is writing to the file right now. Try again in a moment.")
    }

    /// 0 also when there is no such file.
    private static func size(_ path: String) -> Int { (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? Int ?? 0 }
    private static func changed(_ path: String) -> [AnyHashable] {
        let about = try? FileManager.default.attributesOfItem(atPath: path)
        // The number of the file as well: a sync may put another one in its place.
        return [about?[.modificationDate] as? Date, about?[.size] as? Int, about?[.systemFileNumber] as? Int]
    }

    deinit {
        statements.values.forEach { sqlite3_finalize($0) }
        sqlite3_close(handle)
    }

    /// Every row of the answer. `read` must not use the database itself.
    public func rows<T>(_ sql: String, _ values: [Value] = [], read: (Row) throws -> T) throws -> [T] {
        let statement = try prepared(sql, values)
        // Also after an error, so that the statement holds no lock and keeps no texts until its next use.
        defer { sqlite3_reset(statement); sqlite3_clear_bindings(statement) }
        var rows: [T] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: rows.append(try read(Row(statement: statement)))
            case SQLITE_DONE: return rows
            default: throw Self.failure(handle, trouble)
            }
        }
    }

    /// A change, or anything else without an answer. Says how many rows changed.
    @discardableResult public func run(_ sql: String, _ values: [Value] = []) throws -> Int {
        _ = try rows(sql, values) { _ in }
        return Int(sqlite3_changes(handle))
    }

    /// Reads the whole file and throws a failure that `isUnreadable` when any of it is damaged. Otherwise damage shows only when
    /// somebody comes to that place. Takes about a third of a second for sixty megabytes.
    public func check() throws {
        guard let found = try rows("PRAGMA quick_check(1)", read: { $0.text(0) }).first, found != "ok" else { return }
        throw Failure(code: SQLITE_CORRUPT, message: "\(trouble): the file is damaged. \(found)")
    }

    /// Several statements in one text, without values. For making tables.
    public func script(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw Self.failure(handle, trouble) }
    }

    /// All of `work` or none of it. Not one inside another.
    @discardableResult public func transaction<T>(_ work: () throws -> T) throws -> T {
        // Takes the right to write at once. Asking for it halfway could fail with half of the work done.
        try run("BEGIN IMMEDIATE")
        do {
            let result = try work()
            try run("COMMIT")
            return result
        } catch {
            // SQLite may have undone it already, for example on a full disk. Then there is nothing left to undo.
            if sqlite3_get_autocommit(handle) == 0 { _ = try? run("ROLLBACK") }
            throw error
        }
    }

    private func prepared(_ sql: String, _ values: [Value]) throws -> OpaquePointer {
        var statement = statements[sql]
        if statement == nil {
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else { throw Self.failure(handle, trouble) }
            statements[sql] = statement
        }
        guard let statement else { throw EngineError(message: "\(trouble): an empty question was asked.") }
        for (place, value) in values.enumerated() {
            let column = Int32(place + 1)
            let code = switch value {
            case .text(let text): text.utf8CString.withUnsafeBufferPointer {
                // -1 is SQLite's "make your own copy" marker, which Swift does not import by name. The count leaves out the closing zero.
                sqlite3_bind_text64(statement, column, $0.baseAddress, sqlite3_uint64($0.count - 1), unsafeBitCast(-1, to: sqlite3_destructor_type.self), UInt8(SQLITE_UTF8))
            }
            case .whole(let number): sqlite3_bind_int64(statement, column, Int64(number))
            case .number(let number): sqlite3_bind_double(statement, column, number)
            case .nothing: sqlite3_bind_null(statement, column)
            }
            guard code == SQLITE_OK else {
                let failure = Self.failure(handle, trouble)
                sqlite3_clear_bindings(statement)
                throw failure
            }
        }
        return statement
    }

    private static func failure(_ handle: OpaquePointer?, _ trouble: String) -> Failure {
        Failure(code: sqlite3_errcode(handle), message: "\(trouble): \(String(cString: sqlite3_errmsg(handle)))")
    }
}
