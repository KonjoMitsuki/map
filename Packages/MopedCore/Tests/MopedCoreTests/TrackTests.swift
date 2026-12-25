import Foundation
import XCTest
@testable import MopedCore

final class TrackTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_700_000_000)

    func fix(_ seconds: Double, _ longitude: Double, accuracy: Double = 5) -> Fix {
        Fix(time: start.addingTimeInterval(seconds), point: GeoPoint(0, longitude), accuracy: accuracy)
    }

    func testE01PauseAndLateDeliveryNeverBridgeSegments() throws {
        var trip = Trip(start: start)
        let now = start.addingTimeInterval(60)
        XCTAssertEqual(trip.accept(fix(0, 0), receivedAt: now, background: false)?.segment, 1)
        try trip.change(to: .paused, at: start.addingTimeInterval(5))
        XCTAssertNil(trip.accept(fix(7, 1), receivedAt: now, background: false))
        try trip.change(to: .recording, at: start.addingTimeInterval(10))
        XCTAssertNil(trip.accept(fix(8, 1), receivedAt: now, background: false))
        XCTAssertEqual(trip.accept(fix(11, 2), receivedAt: now, background: true)?.segment, 2)
        XCTAssertEqual(trip.distanceMeters, 0)
        XCTAssertEqual(trip.backgroundCount, 1)
        XCTAssertEqual(trip.gapCount, 0)
        XCTAssertNil(trip.averageKmh)
        try trip.change(to: .finished, at: now)
        XCTAssertThrowsError(try trip.change(to: .recording, at: now))
        XCTAssertNil(trip.accept(fix(60, 2), receivedAt: now, background: false))
    }

    func testE05GapsJumpsAndPoorAccuracyDoNotInflateDistance() {
        var trip = Trip(start: start)
        let now = start.addingTimeInterval(90)
        let samples = [fix(0, 0), fix(1, 1), fix(4, 1, accuracy: 120), fix(10, 0.001),
                       fix(60, 10), fix(65, 10)].compactMap {
            trip.accept($0, receivedAt: now, background: true)
        }
        XCTAssertEqual(samples.map(\.quality), [.usable, .jump, .inaccurate, .usable, .usable, .usable])
        XCTAssertEqual(samples.map(\.segment), [1, 1, 1, 1, 2, 2])
        XCTAssertEqual(trip.gapCount, 1)
        XCTAssertEqual(trip.rejectedCount, 2)
        XCTAssertEqual(trip.distanceMeters, 111.2, accuracy: 0.1)
        XCTAssertEqual(trip.movingSeconds, 10)
        XCTAssertEqual(trip.averageKmh ?? 0, 40.03, accuracy: 0.1)
    }

    func testE05RejectsInvalidStaleDuplicateAndFuturePoints() {
        var trip = Trip(start: start)
        let now = start.addingTimeInterval(10)
        for point in [fix(-1, 0), fix(0, 181), fix(1, .nan), fix(2, 0, accuracy: -1),
                      fix(20, 0), fix(5, 0), fix(5, 0), fix(4, 0)] {
            _ = trip.accept(point, receivedAt: now, background: false)
        }
        XCTAssertEqual(trip.usableCount, 1)
        XCTAssertEqual(trip.lastUsable, fix(5, 0))
        XCTAssertThrowsError(try trip.change(to: .paused, at: start))
    }
}
