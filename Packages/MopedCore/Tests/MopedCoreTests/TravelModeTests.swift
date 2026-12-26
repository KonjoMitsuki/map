import Foundation
import XCTest
@testable import MopedCore

final class TravelModeTests: XCTestCase {
    private var files: [URL] = []
    private func file() -> URL {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        files.append(path)
        return path
    }
    override func tearDownWithError() throws {
        for path in files where FileManager.default.fileExists(atPath: path.path) {
            try FileManager.default.removeItem(at: path)
        }
    }

    func testE04ManualModeOnlyChangesClosedTripMetadata() async throws {
        let url = file()
        let store = try Journal(url: url)
        let time = Date(timeIntervalSince1970: 1_700_000_000)
        let trip = try await store.start(at: time)
        do {
            try await store.setTravelMode(.walking, for: trip.id)
            XCTFail("記録中への上書きはしない")
        } catch TripError.alreadyActive {}
        let raw = try await store.record([
            Fix(time: time, point: GeoPoint(0, 0), accuracy: 3),
            Fix(time: time.addingTimeInterval(10), point: GeoPoint(0.0001, 0), accuracy: 3)
        ], for: trip.id, receivedAt: time.addingTimeInterval(10), background: false)
        let closed = try await store.change(to: .finished, at: time.addingTimeInterval(30))
        try await store.setTravelMode(.moped, for: trip.id)
        let reopened = try Journal(url: url)
        let rows = try await reopened.trips()
        var expected = closed
        expected.travelMode = .moped
        XCTAssertEqual(rows, [expected])
        let samples = try await reopened.samples(for: trip.id)
        XCTAssertEqual(samples, raw.samples)
        try await reopened.setTravelMode(.unclassified, for: trip.id)
        let cleared = try await reopened.trips()
        XCTAssertEqual(cleared, [closed])
    }

    func testE04LegacyBackupAndLabelledBackupRemainImportable() async throws {
        let source = try Journal(url: file())
        let t = Date(timeIntervalSince1970: 1_700_000_000)
        let id = try await source.start(at: t).id
        _ = try await source.change(to: .finished, at: t)
        let legacy = try await source.exportBackup()
        XCTAssertFalse(String(decoding: legacy, as: UTF8.self).contains("\"travelMode\""))
        let a = try Journal(url: file())
        _ = try await a.restore(legacy)
        let old = try await a.trips()
        XCTAssertEqual(old.first?.effectiveTravelMode, .unclassified)
        try await a.setTravelMode(.bicycle, for: id)
        let labelled = try await a.exportBackup()
        let b = try Journal(url: file())
        let n = try await b.restore(labelled)
        XCTAssertEqual(n, 1)
        let dup = try await b.restore(labelled)
        XCTAssertEqual(dup, 0)
        let new = try await b.trips()
        XCTAssertEqual(new.first?.effectiveTravelMode, .bicycle)
        do {
            _ = try await b.restore(legacy)
            XCTFail("異なる属性の同一IDを上書きしない")
        } catch TripError.conflict {}
    }

    func testE04IntersectsModeAndPeriodButCanOpenOneTripExplicitly() throws {
        let boundary = Date(timeIntervalSince1970: 1_700_000_000)
        func trip(_ seconds: Double, _ mode: TravelMode?) throws -> Trip {
            let date = boundary.addingTimeInterval(seconds)
            var value = Trip(start: date)
            try value.change(to: .finished, at: date)
            value.travelMode = mode
            return value
        }
        let old = try trip(-1, .moped)
        let included = try trip(0, .moped)
        let bike = try trip(1, .bicycle)
        let unknown = try trip(2, nil)
        let open = Trip(start: boundary)
        let all = [old, included, bike, unknown, open]
        XCTAssertEqual(all.filter { $0.matchesLayer(since: boundary, mode: .moped) }.map(\.id), [included.id])
        XCTAssertEqual(all.filter { $0.matchesLayer(since: nil, mode: .unclassified) }.map(\.id), [unknown.id])
        XCTAssertEqual(all.filter { $0.matchesLayer(since: nil, mode: nil) }.count, 4)
        XCTAssertEqual(all.filter { $0.matchesLayer(since: boundary, mode: .walking, selected: old.id) }.map(\.id), [old.id])
    }
}

