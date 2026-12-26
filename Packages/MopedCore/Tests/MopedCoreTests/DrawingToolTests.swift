import Foundation
import XCTest
import MopedCore

final class DrawingToolTests: XCTestCase {
    let points = [GeoPoint(0, 0), GeoPoint(0, 0.01), GeoPoint(0.01, 0.01)]
    func testA02ClosesOutlineOnceAndRejectsDegenerateShapes() throws {
        let mark = try XCTUnwrap(Mark.drawing(tool: .outline, points: points, title: "範囲"))
        XCTAssertEqual(mark.points, points + [points[0]])
        XCTAssertEqual(Mark.Tool.outline.displayPoints(mark.points), mark.points)
        XCTAssertTrue(mark.isValid)
        XCTAssertNil(Mark.drawing(tool: .outline, points: [points[0], points[1], points[0]], title: "往復のみ"))
        XCTAssertNil(Mark.drawing(tool: .outline, points: [points[0], points[1], GeoPoint(0, 0.02)], title: "直線"))
    }

    func testA02HighlightAndExistingLineSurviveBackupAndRestore() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let a = try Journal(url: folder.appendingPathComponent("a"))
        let b = try Journal(url: folder.appendingPathComponent("b"))
        let wide = try XCTUnwrap(Mark.drawing(tool: .highlighter, points: points, title: "強調"))
        let legacy = Mark(points: points, title: "従来の線")
        let outline = try XCTUnwrap(Mark.drawing(tool: .outline, points: points, title: "範囲"))
        for mark in [wide, legacy, outline] { try await a.save(mark) }
        let backup = try await a.exportBackup()
        let count = try await b.restore(backup)
        XCTAssertEqual(count, 3)
        let saved = try await b.marks()
        for mark in [wide, legacy, outline] {
            let copy = try XCTUnwrap(saved.first { $0.id == mark.id })
            XCTAssertEqual(copy.title, mark.title)
            XCTAssertEqual(copy.points, mark.points)
            XCTAssertEqual(copy.tool, mark.tool)
            XCTAssertEqual(copy.ink, mark.ink)
            XCTAssertEqual(copy.width, mark.width)
            XCTAssertEqual(copy.createdAt.timeIntervalSince1970, mark.createdAt.timeIntervalSince1970, accuracy: 0.000001)
        }
        let secondImport = try await b.restore(backup)
        XCTAssertEqual(secondImport, 0)
        XCTAssertNil(legacy.tool)
        XCTAssertEqual(wide.points, points)
        XCTAssertGreaterThan(wide.width, legacy.width)
        XCTAssertLessThan(try XCTUnwrap(wide.tool).opacity, 1)
    }
}
