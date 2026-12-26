import Foundation
import MopedCore
import XCTest

final class ViewportBookmarkTests: XCTestCase {
    private func withFile(_ action: (URL) throws -> Void) throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        try action(dir.appendingPathComponent("viewport.json"))
    }

    func testM03M06RelaunchRestoresUserPanAndZoomAcrossFlatMaps() throws {
        try withFile { url in
            let store = ViewportBookmark(url: url)
            XCTAssertNil(store.read())
            let size = CGSize(width: 390, height: 700)
            let start = Viewport(center: GeoPoint(0, 0), widthDegrees: 0.08)
            let moved = Projection(viewport: start, size: size, drag: CGSize(width: 30, height: 20), scale: 2).viewport
            try store.write(start)
            try store.write(moved)
            let restored = try XCTUnwrap(ViewportBookmark(url: url).read())
            XCTAssertEqual(moved, restored)
            let next = Projection(viewport: restored, size: size).viewport
            XCTAssertLessThan(moved.center.meters(to: next.center), 0.001)
            XCTAssertEqual(moved.widthDegrees, next.widthDegrees, accuracy: 1e-9)
        }
    }

    func testM06InvalidOrCorruptCameraCannotReplaceSavedCamera() throws {
        try withFile { url in
            let store = ViewportBookmark(url: url)
            let good = Viewport(center: GeoPoint(0, 0), widthDegrees: 0.1)
            try store.write(good)
            for (latitude, width) in [(91.0, 1.0), (0, 0), (0, -1), (0, 361), (0, Double.infinity)] {
                XCTAssertThrowsError(try store.write(Viewport(center: GeoPoint(latitude, 0), widthDegrees: width)))
                XCTAssertEqual(store.read(), good)
            }
            try Data("{".utf8).write(to: url)
            XCTAssertNil(store.read())
            try JSONEncoder().encode(Viewport(center: GeoPoint(0, 181), widthDegrees: 1)).write(to: url)
            XCTAssertNil(store.read())
        }
    }
}
