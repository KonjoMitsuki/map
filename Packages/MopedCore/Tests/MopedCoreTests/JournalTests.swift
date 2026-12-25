import Foundation
import XCTest
@testable import MopedCore

final class JournalTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)
    private var files: [URL] = []

    private func file() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        files.append(url)
        return url
    }

    override func tearDownWithError() throws {
        for url in files { try FileManager.default.removeItem(at: url) }
    }

    private func fix(_ seconds: Double, _ longitude: Double = 0) -> Fix {
        Fix(time: start.addingTimeInterval(seconds), point: GeoPoint(0, longitude), accuracy: 3)
    }

    func testE02S01RelaunchPreservesCommittedBatchAndMarksItInterrupted() async throws {
        let url = file()
        let id: UUID
        do {
            let db = try Journal(url: url)
            id = try await db.start(at: start).id
            _ = try await db.record([fix(1), fix(4, 0.0001), fix(5, 14)], for: id, background: true)
        }
        let reopened = try Journal(url: url)
        let trips = try await reopened.trips()
        let samples = try await reopened.samples(for: id)
        XCTAssertEqual(reopened.recoveredCount, 1)
        XCTAssertEqual(trips.first?.state, .interrupted)
        XCTAssertEqual(trips.first?.updatedAt, fix(5).time)
        XCTAssertEqual(trips.first?.backgroundCount, 2)
        XCTAssertEqual(samples.map(\.quality), [.usable, .usable, .jump])
        XCTAssertEqual(try Journal(url: url).recoveredCount, 0)
    }

    func testE01S01RejectsSecondStartStaleCallbacksAndActiveDeletion() async throws {
        let db = try Journal(url: file())
        let first = try await db.start(at: start)
        do {
            _ = try await db.start()
            XCTFail("二重開始")
        } catch TripError.alreadyActive {}
        do {
            try await db.deleteTrip(first.id)
            XCTFail("記録中の削除")
        } catch TripError.alreadyActive {}
        _ = try await db.change(to: .finished)
        _ = try await db.start()
        do {
            _ = try await db.record([fix(5)], for: first.id, background: false)
            XCTFail("前の記録への追記")
        } catch TripError.invalidTransition {}
        do {
            _ = try await db.exportBackup()
            XCTFail("記録中の書き出し")
        } catch TripError.alreadyActive {}
    }

    func testE02S01BatchAndCountersRollBackTogetherOnWriteFailure() async throws {
        let url = file()
        let db = try Journal(url: url)
        let trip = try await db.start(at: start)
        let control = try Database(url: url)
        try control.execute("""
            CREATE TRIGGER fail_update BEFORE UPDATE ON trips
            BEGIN SELECT RAISE(ABORT, 'test'); END
            """)
        do {
            _ = try await db.record([fix(1), fix(2)], for: trip.id, background: true)
            XCTFail("集計の保存失敗を見落とした")
        } catch is Database.Failure {}
        let rows = try await db.samples(for: trip.id)
        let summary = try await db.trips()
        XCTAssertTrue(rows.isEmpty)
        XCTAssertEqual(summary, [trip])
        try control.execute("DROP TRIGGER fail_update")
        let result = try await db.record([fix(1), fix(2)], for: trip.id, background: true)
        XCTAssertEqual(result.samples.count, 2)
        XCTAssertEqual(result.trip.backgroundCount, 2)
    }

    func testE03E04EachTripAndGapHaveIndependentLines() async throws {
        let db = try Journal(url: file())
        var ids: [UUID] = []
        for _ in 0..<2 {
            let id = try await db.start(at: start).id
            ids.append(id)
            _ = try await db.record([fix(0), fix(1, 1), fix(2, 0.0001), fix(50)],
                                    for: id, background: false)
            _ = try await db.change(to: .finished)
        }
        let lines = try await db.lines(for: ids)
        XCTAssertEqual(lines.map(\.points.count), [2, 1, 2, 1])
        try await db.deleteTrip(ids[0])
        let deleted = try await db.samples(for: ids[0])
        let kept = try await db.samples(for: ids[1])
        XCTAssertTrue(deleted.isEmpty)
        XCTAssertEqual(kept.count, 4)
    }

    func testA01A02S02BackupRoundTripAndIdempotentImport() async throws {
        let original = try Journal(url: file())
        let id = try await original.start(at: start).id
        _ = try await original.record([fix(0), fix(5, 0.0001)], for: id, background: false)
        _ = try await original.change(to: .paused)
        _ = try await original.change(to: .finished)
        var pin = Mark(points: [GeoPoint(0, 0)], title: "テスト地点")
        pin.memo = "記号 ' ? ;"
        pin.kind = .prohibited
        try await original.save(pin)
        let line = Mark(points: [GeoPoint(0, 0), GeoPoint(0.2, 0.2)], title: "線")
        try await original.save(line)
        let data = try await original.exportBackup()
        let copy = try Journal(url: file())
        let added = try await copy.restore(data)
        let duplicate = try await copy.restore(data)
        let marks = try await copy.marks()
        let samples = try await copy.samples(for: id)
        XCTAssertEqual(added, 3)
        XCTAssertEqual(duplicate, 0)
        XCTAssertEqual(marks.first(where: \.isPin)?.memo, pin.memo)
        XCTAssertEqual(marks.first(where: { !$0.isPin })?.points, line.points)
        XCTAssertEqual(samples.map(\.fix), [fix(0), fix(5, 0.0001)])
        try await copy.deleteMark(pin.id)
        let remaining = try await copy.marks()
        XCTAssertEqual(remaining.map(\.id), [line.id])
    }

    func testS02ConflictRollsBackEarlierInserts() async throws {
        let original = try Journal(url: file())
        _ = try await original.start()
        _ = try await original.change(to: .finished)
        var pin = Mark(points: [GeoPoint(0, 0)], title: "原本")
        try await original.save(pin)
        let backup = try await original.exportBackup()
        let destination = try Journal(url: file())
        pin.title = "変更済み"
        try await destination.save(pin)
        do {
            _ = try await destination.restore(backup)
            XCTFail("競合を検出できていない")
        } catch TripError.conflict {}
        let trips = try await destination.trips()
        let marks = try await destination.marks()
        XCTAssertTrue(trips.isEmpty)
        XCTAssertEqual(marks.first?.title, "変更済み")
    }

    func testS02UnknownFormatAndInvalidCoordinatesAreRejected() async throws {
        let db = try Journal(url: file())
        do {
            _ = try await db.restore(Data(#"{"format":42,"entries":[],"marks":[]}"#.utf8))
            XCTFail("未知の形式")
        } catch TripError.incompatibleBackup {}
        do {
            try await db.save(Mark(points: [GeoPoint(91, 0)], title: "無効"))
            XCTFail("不正な緯度")
        } catch TripError.invalidData {}
    }

    func testS02IncompleteOrOutOfRangeBackupLeavesJournalEmpty() async throws {
        let source = try Journal(url: file())
        let trip = try await source.start(at: start)
        _ = try await source.record([fix(5)], for: trip.id, background: false)
        _ = try await source.change(to: .finished)
        let backup = try await source.exportBackup()
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: backup) as? [String: Any])
        let entry = try XCTUnwrap((object["entries"] as? [[String: Any]])?.first)
        var summary = try XCTUnwrap(entry["trip"] as? [String: Any])
        let destination = try Journal(url: file())
        for key in ["samples", "updatedAt"] {
            var malformed = entry
            if key == "samples" {
                malformed[key] = []
            } else {
                summary[key] = 1e25
                malformed["trip"] = summary
            }
            object["entries"] = [malformed]
            do {
                _ = try await destination.restore(JSONSerialization.data(withJSONObject: object))
                XCTFail("異常なバックアップを取り込んだ")
            } catch TripError.invalidData {}
        }
        let saved = try await destination.trips()
        XCTAssertTrue(saved.isEmpty)
    }
}
