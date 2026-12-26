import Foundation
import MopedCore
import XCTest

final class RestrictionTests: XCTestCase {
    func testA04ReasonDoesNotDetermineAvoidanceAndDirectionOnlyAppliesToOpenLines() throws {
        var p = Mark(points: [GeoPoint(0, 0)], title: "合成の急坂")
        var info = Mark.Restriction()
        info.reason = .steep
        info.condition = "雨の日のみ"
        p.kind = .caution
        p.restriction = info
        XCTAssertTrue(p.isValid)
        XCTAssertFalse(p.avoidanceRequested)
        p.kind = .prohibited
        XCTAssertTrue(p.isValid)
        XCTAssertTrue(p.avoidanceRequested)
        info.direction = .drawn
        p.restriction = info
        XCTAssertFalse(p.isValid)
        let points = [GeoPoint(0, 0), GeoPoint(0.01, 0), GeoPoint(0.01, 0.01)]
        var loop = try XCTUnwrap(Mark.drawing(tool: .outline, points: points, title: "範囲"))
        loop.kind = .caution
        loop.restriction = info
        XCTAssertFalse(loop.isValid)
    }

    func testA04OpenLineBackupRoundTripAndLegacyAvoidance() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: url) }
        let a = try Journal(url: url.appendingPathComponent("a"))
        let b = try Journal(url: url.appendingPathComponent("b"))
        var line = Mark(points: [GeoPoint(0, 0), GeoPoint(0, 0.01)], title: "合成区間")
        line.kind = .prohibited
        XCTAssertTrue(line.isValid && line.avoidanceRequested)
        XCTAssertNil(line.restriction)
        var info = Mark.Restriction()
        info.reason = .danger
        info.direction = .reverse
        info.condition = "夜間"
        line.restriction = info
        try await a.save(line)
        let backup = try await a.exportBackup()
        let count = try await b.restore(backup)
        let mark = try await b.marks().first
        XCTAssertEqual(count, 1)
        XCTAssertEqual(mark?.restriction, info)
        XCTAssertEqual(mark?.points, line.points)
        XCTAssertEqual(mark?.avoidanceRequested, true)
    }
}
