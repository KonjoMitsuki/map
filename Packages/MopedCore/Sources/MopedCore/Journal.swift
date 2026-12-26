import Foundation

/// E01・E02・S01: アプリに一つだけ作る。地図の生成・破棄と寿命を分ける。
public actor Journal {
    private let db: Database
    private var active: Trip?
    public nonisolated let recoveredCount: Int

    public init(url: URL) throws {
        let connection = try Database(url: url)
        let saved: [Trip] = try connection.fetch("SELECT body FROM trips")
        let unfinished = saved.filter(\.isOpen)
        try connection.transaction {
            for var trip in unfinished {
                // 終了時刻は復帰時刻でなく、最後に保存できた時刻とする。
                try trip.change(to: .interrupted, at: trip.updatedAt)
                try connection.save(trip)
            }
        }
        recoveredCount = unfinished.count
        db = connection
    }

    public func start(at date: Date = Date()) throws -> Trip {
        guard active == nil else { throw TripError.alreadyActive }
        let trip = Trip(start: date)
        try db.save(trip)
        active = trip
        return trip
    }

    public func change(to state: TripState, at date: Date = Date()) throws -> Trip {
        guard var trip = active else { throw TripError.invalidTransition }
        try trip.change(to: state, at: date)
        try db.save(trip)
        active = trip.isOpen ? trip : nil
        return trip
    }

    public func record(_ fixes: [Fix], for id: UUID, receivedAt date: Date = Date(),
                       background: Bool) throws -> (trip: Trip, samples: [Sample]) {
        guard var trip = active, trip.id == id, trip.state == .recording else {
            throw TripError.invalidTransition
        }
        let samples = fixes.compactMap { trip.accept($0, receivedAt: date, background: background) }
        if !samples.isEmpty {
            try db.transaction {
                try db.save(samples, for: id)
                try db.save(trip)
            }
            active = trip
        }
        return (trip, samples)
    }

    public func trips() throws -> [Trip] {
        let rows: [Trip] = try db.fetch("SELECT body FROM trips")
        return rows.sorted { $0.startedAt > $1.startedAt }
    }

    public func samples(for id: UUID) throws -> [Sample] {
        try db.fetch("SELECT body FROM samples WHERE trip=? ORDER BY seq", id: id)
    }

    public func lines(for ids: [UUID]) throws -> [TrackLine] {
        var result: [TrackLine] = []
        for id in ids {
            var track: [TrackLine] = []
            TrackLine.append(try samples(for: id), to: &track)
            for index in track.indices { track[index].thin() }
            result += track
        }
        return result
    }

    /// E04：保存済みの履歴にだけ手段を付ける。時刻・統計・測位点は変更しない。
    public func setTravelMode(_ mode: TravelMode, for id: UUID) throws {
        let rows: [Trip] = try db.fetch("SELECT body FROM trips WHERE id=?", id: id)
        guard var trip = rows.first else { throw TripError.invalidData }
        guard !trip.isOpen else { throw TripError.alreadyActive }
        trip.travelMode = mode == .unclassified ? nil : mode
        try db.save(trip)
    }

    public func deleteTrip(_ id: UUID) throws {
        guard active?.id != id else { throw TripError.alreadyActive }
        try db.execute("DELETE FROM trips WHERE id=?", id: id)
    }

    public func marks() throws -> [Mark] {
        try db.fetch("SELECT body FROM marks ORDER BY rowid DESC")
    }

    public func save(_ mark: Mark) throws {
        guard mark.isValid else { throw TripError.invalidData }
        try db.save(mark)
    }

    public func deleteMark(_ id: UUID) throws {
        try db.execute("DELETE FROM marks WHERE id=?", id: id)
    }

    private struct Entry: Codable {
        let trip: Trip
        let samples: [Sample]

        func validate() throws {
            guard !trip.isOpen, trip.startedAt >= .distantPast, trip.updatedAt <= .distantFuture,
                  trip.elapsed >= 0, trip.distanceMeters >= 0, trip.gapCount >= 0,
                  trip.movingSeconds >= 0, trip.movingSeconds <= trip.elapsed + 0.001 else {
                throw TripError.invalidData
            }
            var lastTime: Date?
            var segment = 0
            var usable = 0
            var background = 0
            var last: Fix?
            for sample in samples {
                guard sample.fix.isValid, sample.fix.time >= trip.startedAt,
                      sample.fix.time <= trip.updatedAt,
                      lastTime.map({ sample.fix.time > $0 }) ?? true else { throw TripError.invalidData }
                lastTime = sample.fix.time
                if sample.quality == .usable {
                    guard sample.fix.accuracy <= Fix.maximumAccuracyMeters, sample.segment > 0,
                          sample.segment == segment || sample.segment == segment + 1
                    else { throw TripError.invalidData }
                    segment = sample.segment
                    usable += 1
                    if sample.receivedInBackground { background += 1 }
                    last = sample.fix
                } else if sample.segment != segment {
                    throw TripError.invalidData
                }
            }
            guard usable == trip.usableCount, samples.count - usable == trip.rejectedCount,
                  background == trip.backgroundCount, segment == trip.segment, last == trip.lastUsable
            else { throw TripError.invalidData }
        }
    }

    private struct Backup: Codable {
        let format: Int
        let entries: [Entry]
        let marks: [Mark]
    }

    public static let maxBackupBytes = 32 * 1024 * 1024

    public func exportBackup() throws -> Data {
        guard active == nil else { throw TripError.alreadyActive }
        let entries = try trips().map { Entry(trip: $0, samples: try samples(for: $0.id)) }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let data = try encoder.encode(Backup(format: 1, entries: entries, marks: marks()))
        guard data.count <= Self.maxBackupBytes else { throw TripError.invalidData }
        return data
    }

    /// S02: 同一のデータは読み飛ばし、同じIDで内容が違う場合は全体を取り消す。
    public func restore(_ data: Data) throws -> Int {
        guard active == nil else { throw TripError.alreadyActive }
        guard data.count <= Self.maxBackupBytes else { throw TripError.invalidData }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let backup = try decoder.decode(Backup.self, from: data)
        guard backup.format == 1 else { throw TripError.incompatibleBackup }
        var seen = Set<UUID>()
        let existingTrips = try trips()
        let existingMarks = try marks()
        var added = 0
        try db.transaction {
            for entry in backup.entries {
                let trip = entry.trip
                guard seen.insert(trip.id).inserted else { throw TripError.invalidData }
                try entry.validate()
                if let existing = existingTrips.first(where: { $0.id == trip.id }) {
                    guard existing == trip, try samples(for: trip.id) == entry.samples
                    else { throw TripError.conflict }
                    continue
                }
                try db.save(trip)
                try db.save(entry.samples, for: trip.id)
                added += 1
            }
            for mark in backup.marks {
                guard mark.isValid, seen.insert(mark.id).inserted else { throw TripError.invalidData }
                if let existing = existingMarks.first(where: { $0.id == mark.id }) {
                    guard existing == mark else { throw TripError.conflict }
                    continue
                }
                try db.save(mark)
                added += 1
            }
        }
        return added
    }
}
