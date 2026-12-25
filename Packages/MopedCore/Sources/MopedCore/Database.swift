import Foundation
#if os(Linux)
import CSQLite
#else
import SQLite3
#endif

/// 接続はJournal内でのみ使用する。SQLや位置データをエラーに含めない。
final class Database {
    struct Failure: Error { let code: Int32 }

    private let handle: OpaquePointer
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(url: URL) throws {
        var db: OpaquePointer?
        let code = sqlite3_open(url.path, &db)
        guard code == SQLITE_OK, let db else {
            sqlite3_close(db)
            throw Failure(code: code)
        }
        handle = db
        encoder.dateEncodingStrategy = .secondsSince1970
        decoder.dateDecodingStrategy = .secondsSince1970
        sqlite3_busy_timeout(db, 2000)
        try execute("PRAGMA foreign_keys = ON")
        try execute("PRAGMA secure_delete = ON")
        try transaction {
            try execute("CREATE TABLE IF NOT EXISTS trips (id TEXT PRIMARY KEY, body BLOB NOT NULL)")
            try execute("""
                CREATE TABLE IF NOT EXISTS samples (
                    seq INTEGER PRIMARY KEY,
                    trip TEXT NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
                    body BLOB NOT NULL
                )
                """)
            try execute("CREATE INDEX IF NOT EXISTS track ON samples(trip, seq)")
            try execute("CREATE TABLE IF NOT EXISTS marks (id TEXT PRIMARY KEY, body BLOB NOT NULL)")
        }
    }

    deinit { sqlite3_close(handle) }

    func transaction(_ work: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE")
        do {
            try work()
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func save(_ trip: Trip) throws {
        // REPLACEは既存行の削除によって軌跡も削除するため使わない。
        try execute("""
            INSERT INTO trips (id, body) VALUES (?, ?)
            ON CONFLICT(id) DO UPDATE SET body=excluded.body
            """, id: trip.id, data: encoder.encode(trip))
    }

    func save(_ samples: [Sample], for id: UUID) throws {
        for sample in samples {
            try execute("INSERT INTO samples (trip, body) VALUES (?, ?)",
                        id: id, data: encoder.encode(sample))
        }
    }

    func save(_ mark: Mark) throws {
        try execute("""
            INSERT INTO marks (id, body) VALUES (?, ?)
            ON CONFLICT(id) DO UPDATE SET body=excluded.body
            """, id: mark.id, data: encoder.encode(mark))
    }

    func fetch<T: Decodable>(_ sql: String, id: UUID? = nil) throws -> [T] {
        var rows: [T] = []
        try execute(sql, id: id) { stmt in
            guard let blob = sqlite3_column_blob(stmt, 0) else { throw TripError.invalidData }
            let data = Data(bytes: blob, count: Int(sqlite3_column_bytes(stmt, 0)))
            rows.append(try self.decoder.decode(T.self, from: data))
        }
        return rows
    }

    func execute(_ sql: String, id: UUID? = nil, data: Data? = nil,
                 onRow: ((OpaquePointer) throws -> Void)? = nil) throws {
        var stmt: OpaquePointer?
        try check(sqlite3_prepare_v2(handle, sql, -1, &stmt, nil))
        guard let stmt else { throw TripError.invalidData }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        if let id {
            try check(sqlite3_bind_text(stmt, 1, id.uuidString, -1, transient))
        }
        if let data {
            try data.withUnsafeBytes {
                try check(sqlite3_bind_blob(stmt, 2, $0.baseAddress, Int32($0.count), transient))
            }
        }
        while true {
            let result = sqlite3_step(stmt)
            if result == SQLITE_DONE { return }
            guard result == SQLITE_ROW else { throw Failure(code: result) }
            try onRow?(stmt)
        }
    }

    private func check(_ result: Int32) throws {
        if result != SQLITE_OK { throw Failure(code: result) }
    }
}
