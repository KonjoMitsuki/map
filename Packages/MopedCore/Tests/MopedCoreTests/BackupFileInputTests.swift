import Foundation
import XCTest
@testable import MopedCore

final class BackupFileInputTests: XCTestCase {
    func testS02ShortReadsAreNotEOFAndOversizeIsBounded() throws {
        var packets = [Data([1]), Data([2,3]), Data([4])]
        let joined = try BackupFileInput.collect(limit: 4) { _ in packets.isEmpty ? nil : packets.removeFirst() }
        XCTAssertEqual(joined, Data([1,2,3,4]))
        var requests = [Int]()
        XCTAssertThrowsError(try BackupFileInput.collect(limit: 4) { n in
            requests.append(n)
            return Data(repeating: 9, count: min(n, 2))
        }) { XCTAssertEqual($0 as? TripError, .invalidData) }
        XCTAssertEqual(requests, [5,3,1])
    }

    func testS02LocalFileExportToFreshJournalAndSecondImportIsNoOp() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = try Journal(url: folder.appendingPathComponent("source.sqlite"))
        let destination = try Journal(url: folder.appendingPathComponent("destination.sqlite"))
        let time = Date(timeIntervalSince1970: 1_700_000_000)
        let trip = try await source.start(at: time)
        _ = try await source.record([Fix(time: time, point: GeoPoint(0,0), accuracy: 1)],
                                    for: trip.id, receivedAt: time, background: false)
        _ = try await source.change(to: .finished, at: time)
        try await source.setTravelMode(.walking, for: trip.id)
        let file = folder.appendingPathComponent("test-backup.json")
        try await source.exportBackup().write(to: file, options: .atomic)
        let data = try BackupFileInput.read(file)
        let n = try await destination.restore(data)
        let duplicate = try await destination.restore(data)
        XCTAssertEqual(n, 1)
        XCTAssertEqual(duplicate, 0)
        let trips = try await destination.trips()
        XCTAssertEqual(trips.first?.effectiveTravelMode, .walking)
        let samples = try await destination.samples(for: trip.id)
        XCTAssertEqual(samples.count, 1)
    }
}

